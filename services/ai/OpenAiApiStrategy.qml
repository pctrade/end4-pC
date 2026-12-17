import QtQuick
import qs.modules.common
import qs.modules.common.functions as CF

ApiStrategy {
    property bool isReasoning: false
    property var streamedToolCalls: []
    property bool toolsComplete: false

    function isDeepSeek(model) {
        return model?.key_id === "deepseek";
    }

    function deepSeekHistory(message, withTools) {
        if (message.role === "tool") {
            return {role: "tool", tool_call_id: message.toolCallId, content: message.functionResponse};
        }
        if (message.role !== "assistant") return {role: message.role, content: message.rawContent};

        let content = message.rawContent;
        let reasoning = message.reasoningContent;
        if (!message.deepSeekMessage) {
            const match = content.match(/^\s*<think>([\s\S]*?)<\/think>\s*/);
            if (match) {
                reasoning = match[1].trim();
                content = content.slice(match[0].length);
            } else if (content.trimStart().startsWith("<think>")) {
                return null;
            }
        }

        const entry = {role: "assistant", content};
        if (withTools || message.toolCalls.length > 0) entry.reasoning_content = reasoning;
        if (message.toolCalls.length > 0) entry.tool_calls = message.toolCalls;
        return entry;
    }

    function collectToolCalls(deltas) {
        for (const delta of deltas) {
            const index = delta.index;
            if (!Number.isInteger(index) || index < 0) continue;
            const call = streamedToolCalls[index] ?? {id: "", type: "function", function: {name: "", arguments: ""}};
            if (delta.id) call.id = delta.id;
            call.function.name += delta.function?.name ?? "";
            call.function.arguments += delta.function?.arguments ?? "";
            streamedToolCalls[index] = call;
        }
    }
    readonly property string localImagePrefix: "__LOCAL_IMAGE_FILE__:"
    
    function buildEndpoint(model: AiModel): string {
        // console.log("[AI] Endpoint: " + model.endpoint);
        return model.endpoint;
    }

    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) {
        const hasPendingFile = (filePath && filePath.length > 0);

        const deepSeek = isDeepSeek(model);
        let formattedMessages = [
            { role: "system", content: systemPrompt }
        ];

        for (let i = 0; i < messages.length; i++) {
            const message = messages[i];
            const isLastMessage = (i === messages.length - 1);

            let imagePath = "";
            if (isLastMessage && hasPendingFile) {
                imagePath = CF.FileUtils.trimFileProtocol(filePath);
            } else if (message.localFilePath && message.localFilePath.length > 0) {
                imagePath = CF.FileUtils.trimFileProtocol(message.localFilePath);
            }

            if (imagePath.length > 0 && message.role === "user") {
                formattedMessages.push({
                    "role": message.role,
                    "content": [
                        {
                            "type": "text",
                            "text": message.rawContent
                        },
                        {
                            "type": "image_url",
                            "image_url": {
                                "url": `${localImagePrefix}${imagePath}`
                            }
                        }
                    ]
                });
            } else if (deepSeek) {
                const entry = deepSeekHistory(message, tools.length > 0);
                if (entry) formattedMessages.push(entry);
            } else if (message.role !== "tool") {
                formattedMessages.push({
                    "role": message.role,
                    "content": message.rawContent
                });
            }
        }

        let baseData = {
            "model": model.model,
            "messages": formattedMessages,
            "stream": true,
            "tools": tools,
            "temperature": temperature,
        };
        if (deepSeek && tools.length === 0) delete baseData.tools;
        return model.extraParams ? Object.assign({}, baseData, model.extraParams) : baseData;
    }

    function buildAuthorizationHeader(apiKeyEnvVarName: string): string {
        return `-H "Authorization: Bearer \$\{${apiKeyEnvVarName}\}"`;
    }

    function buildScriptFileSetup(filePath) {
        return "mkdir -p /tmp/quickshell/ai\n";
    }

    function finalizeScriptContent(scriptContent: string): string {
        if (!scriptContent.includes(localImagePrefix)) {
            return scriptContent;
        }

        const dataMarker = " --data '";
        const markerIndex = scriptContent.lastIndexOf(dataMarker);
        if (markerIndex === -1) return scriptContent;

        const beforeData = scriptContent.substring(0, markerIndex);
        let afterData = scriptContent.substring(markerIndex + dataMarker.length);
        if (afterData.endsWith("\n")) afterData = afterData.slice(0, -1);
        if (afterData.endsWith("'")) afterData = afterData.slice(0, -1);

        const jsonPayload = afterData.replace(/'\\''/g, "'");

        const curlCmdIndex = beforeData.lastIndexOf("curl ");
        const prefixBeforeCurl = beforeData.substring(0, curlCmdIndex);
        const curlCmd = beforeData.substring(curlCmdIndex);

        const pythonScriptPath = `${CF.FileUtils.trimFileProtocol(Directories.scriptPath)}/ai/prepare-openai-payload.py`;

        let res = "";
        res += prefixBeforeCurl;
        res += `cat << 'QUICKSHELL_AI_PAYLOAD_EOF' > /tmp/quickshell/ai/payload_template.json\n`;
        res += `${jsonPayload}\n`;
        res += `QUICKSHELL_AI_PAYLOAD_EOF\n\n`;
        res += `python3 '${pythonScriptPath}' /tmp/quickshell/ai/payload_template.json /tmp/quickshell/ai/payload.json\n\n`;
        res += `${curlCmd} --data-binary "@/tmp/quickshell/ai/payload.json"\n`;
        return res;
    }

    function parseResponseLine(line, message) {
        // Remove 'data: ' prefix if present and trim whitespace
        let cleanData = line.trim();
        if (cleanData.startsWith("data:")) {
            cleanData = cleanData.slice(5).trim();
        }

        // console.log("[AI] OpenAI: Data:", cleanData);
        
        // Handle special cases
        if (!cleanData || cleanData.startsWith(":")) return {};
        if (cleanData === "[DONE]") {
            return { finished: true };
        }
        
        // Real stuff
        try {
            const dataJson = JSON.parse(cleanData);

            // Error response handling
            if (dataJson.error) {
                const errorMsg = `**Error**: ${dataJson.error.message || JSON.stringify(dataJson.error)}`;
                message.rawContent += errorMsg;
                message.content += errorMsg;
                return { finished: true };
            }

            const choice = dataJson.choices?.[0];
            if (message.deepSeekMessage) {
                const delta = choice?.delta;
                message.reasoningContent += delta?.reasoning_content ?? delta?.reasoning ?? "";
                message.rawContent += delta?.content ?? "";
                message.content = message.rawContent;
                if (delta?.tool_calls) collectToolCalls(delta.tool_calls);
                if (choice?.finish_reason === "tool_calls") toolsComplete = true;
            }

            let newContent = "";

            const responseContent = !message.deepSeekMessage && (choice?.delta?.content || dataJson.message?.content);
            const responseReasoning = !message.deepSeekMessage && (choice?.delta?.reasoning || choice?.delta?.reasoning_content);

            if (responseContent && responseContent.length > 0) {
                if (isReasoning) {
                    isReasoning = false;
                    const endBlock = "\n\n</think>\n\n";
                    message.content += endBlock;
                    message.rawContent += endBlock;
                }
                newContent = responseContent;
            } else if (responseReasoning && responseReasoning.length > 0) {
                if (!isReasoning) {
                    isReasoning = true;
                    const startBlock = "\n\n<think>\n\n";
                    message.rawContent += startBlock;
                    message.content += startBlock;
                }
                newContent = responseReasoning;
            }

            message.content += newContent;
            message.rawContent += newContent;

            // Usage metadata
            if (dataJson.usage) {
                return {
                    tokenUsage: {
                        input: dataJson.usage.prompt_tokens ?? -1,
                        output: dataJson.usage.completion_tokens ?? -1,
                        total: dataJson.usage.total_tokens ?? -1
                    }
                };
            }

            if (dataJson.done) {
                return { finished: true };
            }
            
        } catch (e) {
            console.log("[AI] OpenAI: Could not parse line: ", e);
            message.rawContent += line;
            message.content += line;
        }
        
        return {};
    }
    
    function onRequestFinished(message) {
        if (!message.deepSeekMessage || !toolsComplete) return {};
        return {toolCalls: streamedToolCalls.filter(call => call?.id && call.function.name)};
    }
    
    function reset() {
        isReasoning = false;
        streamedToolCalls = [];
        toolsComplete = false;
    }

}
