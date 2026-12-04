import QtQuick
import qs.modules.common

/**
 * Antigravity CLI (`agy`) as a sidebar model: an agent that looks things up on this computer itself
 * (read-only commands) and answers. Runs `agy -p ... --output-format stream-json` instead of curl, and
 * continues the same agy conversation for follow-ups (conversationId; cleared with the chat).
 */
ApiStrategy {
    id: strategy

    property string conversationId: ""
    property string prompt: ""
    property string family: ""                      // picker entry's agy model family ("" = agy's default)
    property var modelIds: []                       // from `agy models` (Ai.qml)
    readonly property string effort: Persistent.states.ai.agyEffort
    property string answer: ""     // agent text so far (all its response steps)
    property int answerStep: -1
    property string lastTool: ""

    // Read-only commands it may run without asking; anything else is refused (headless agy can't prompt).
    readonly property var allowedCommands: [
        "cat", "ls", "head", "tail", "grep", "rg", "find", "fd", "jq", "wc", "stat", "file", "du", "df", "lsblk",
        "free", "uname", "lscpu", "ps", "pgrep", "readlink", "realpath", "which", "whereis", "date", "uptime",
        "hyprctl getoption", "hyprctl binds", "hyprctl clients", "hyprctl monitors", "hyprctl layers",
        "hyprctl devices", "hyprctl workspaces", "hyprctl activewindow", "hyprctl version", "hyprctl configerrors",
        "systemctl status", "systemctl --user status", "systemctl list-units", "systemctl --user list-units",
        "journalctl", "git log", "git status", "git diff", "git show", "git branch", "pacman -Q", "pacman -Qi",
        "flatpak list", "playerctl status", "playerctl metadata", "busctl --user list", "qs log", "ollama list",
        "nvidia-smi", "sensors", "ip addr", "fastfetch"
    ]

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function buildEndpoint(model) { return ""; }
    function buildAuthorizationHeader(apiKeyEnvVarName) { return ""; }

    // family + effort -> an agy model id: that effort, else the nearest one the family has
    function modelId() {
        if (!strategy.family || strategy.modelIds.includes(strategy.family)) return strategy.family;
        const order = ["low", "medium", "high", "xhigh"];
        const want = Math.max(0, order.indexOf(strategy.effort));
        const byDistance = order.map((e, i) => ({ e, d: Math.abs(i - want) + (i > want ? 0.5 : 0) })).sort((a, b) => a.d - b.d);
        for (const c of byDistance) {
            if (strategy.modelIds.includes(`${strategy.family}-${c.e}`)) return `${strategy.family}-${c.e}`;
        }
        return strategy.family;
    }

    function buildRequestData(model, messages, systemPrompt, temperature, tools, filePath) {
        strategy.family = model.model === "agy" ? "" : model.model;
        const last = messages.length > 0 ? messages[messages.length - 1] : null;
        if (last && last.functionName === "run_shell_command" && strategy.conversationId !== "") {
            // The user answered a proposed change: tell agy what happened so it can check and report
            const rejected = (last.functionResponse ?? "").includes("rejected by user");
            strategy.prompt = rejected
                ? "[The user rejected the proposed change; nothing ran.] Acknowledge briefly; offer another way only if there is one."
                : "[The user approved the proposed change and it ran. Its output:]\n" + (last.functionResponse ?? "")
                  + "\n[Check with read-only commands that it worked, then tell the user the result in 1-3 sentences.]";
            return {};
        }
        const users = messages.filter(m => m.role === "user" && !m.functionName);
        const question = users.length > 0 ? users[users.length - 1].rawContent || users[users.length - 1].content : "";
        // First turn of an agy conversation: say where it is and what it may do (the chat's system prompt
        // with the settings list comes along). Follow-ups continue the conversation, so just the question.
        strategy.prompt = strategy.conversationId !== "" ? question
            : "[From the desktop's AI sidebar, not typed by the user]\n"
              + "You are the AI in the user's desktop sidebar. Answer questions about this computer and its setup by "
              + "looking things up yourself (read files, run read-only commands) instead of guessing. You can't change, "
              + "create or delete anything yourself and must not write plans or files: only commands like cat, ls, grep, "
              + "find, jq and read-only hyprctl/systemctl/git queries are allowed, others are refused. Their setup notes: "
              + "~/end4-pc-setup.md and ~/AGENTS.md (follow its rules, e.g. Hyprland changes go only in "
              + "~/.config/hypr/custom/*.lua, shell settings in ~/.config/illogical-impulse/config.json).\n"
              + "When the user asks you to change something: investigate first, then say in 1-3 sentences exactly what you "
              + "will change and how that does what they asked, and end your reply with ONE fenced block:\n"
              + "```proposed-change\n<the bash commands that make the change>\n```\n"
              + "The desktop shows it to the user with Approve/Reject; if approved it runs and you get its output. Keep "
              + "changes minimal and reversible (back up a file before editing it). Answer briefly in plain markdown.\n\n"
              + systemPrompt + "\n\n[Question]\n" + question;
        return {};
    }

    function finalizeScriptContent(scriptContent) {
        // Outside agy's terminal sandbox (user's choice, 2026-12-04): the sandbox hid ~/.config and hyprctl.
        // Commands it runs itself are still limited to the read-only list; changes only go through Approve.
        const settings = { enableTerminalSandbox: false, permissions: { allow: strategy.allowedCommands.map(c => `command(${c})`) } };
        const id = strategy.modelId();
        return "#!/usr/bin/env bash\ncd \"$HOME\" || exit 1\n"
            + "exec agy -p " + shellQuote(strategy.prompt)
            + (id ? " --model " + shellQuote(id) : " --effort " + shellQuote(strategy.effort))
            + " --output-format stream-json --print-timeout 300s"
            + " --settings " + shellQuote(JSON.stringify(settings))
            + (strategy.conversationId ? " --conversation " + shellQuote(strategy.conversationId) : "")
            + " 2>&1\n";
    }

    function show(message) {
        const looking = strategy.lastTool ? `*Looking: \`${strategy.lastTool}\`…*\n\n` : "";
        message.content = strategy.answer.length > 0 ? strategy.answer : looking;
        message.rawContent = message.content;
        message.thinking = message.content.length === 0; // keep the thinking animation until there's something to show
    }

    function parseResponseLine(line, message) {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            // agy's own errors (e.g. a refused command) come as plain text
            strategy.answer += (strategy.answer ? "\n\n" : "") + line;
            strategy.show(message);
            return {};
        }
        if (ev.event === "init") {
            strategy.conversationId = ev.conversation_id ?? strategy.conversationId;
            message.thinking = true;
            return {};
        }
        if (ev.event === "step_update") {
            const s = ev.step_update;
            if (s.step_type === "tool" && s.state === "ACTIVE") {
                const p = s.tool_info?.parameters ?? {};
                strategy.lastTool = p.CommandLine ?? p.Command ?? p.command ?? p.Path ?? p.AbsolutePath ?? s.tool_name ?? "";
                strategy.show(message);
            } else if (s.step_type === "agent_response" && s.text_delta) {
                if (strategy.answerStep !== -1 && s.step_index !== strategy.answerStep && strategy.answer.length > 0)
                    strategy.answer += "\n\n";
                strategy.answerStep = s.step_index;
                strategy.answer += s.text_delta;
                strategy.show(message);
            }
            if (s.usage)
                return { tokenUsage: { input: s.usage.input_tokens ?? -1, output: s.usage.output_tokens ?? -1, total: s.usage.total_tokens ?? -1 } };
            return {};
        }
        if (ev.event === "result") {
            const r = ev.result ?? {};
            if (strategy.answer.trim().length === 0 && r.response) strategy.answer = r.response;
            if (r.status && r.status !== "SUCCESS" && strategy.answer.trim().length === 0) strategy.answer = `agy: ${r.status}`;
            strategy.lastTool = "";
            // A proposed change: show the explanation, hand the commands to the sidebar's Approve/Reject
            const change = /```proposed-change\n([\s\S]*?)```/.exec(strategy.answer);
            if (change && change[1].trim().length > 0) {
                strategy.answer = strategy.answer.replace(change[0], "").trim();
                strategy.show(message);
                message.functionName = "run_shell_command";
                return { finished: true, functionCall: { name: "run_shell_command", args: { command: change[1].trim() } } };
            }
            strategy.show(message);
            return { finished: true };
        }
        return {};
    }

    function onRequestFinished(message) {
        if (strategy.answer.trim().length === 0) {
            strategy.answer = "agy finished without an answer.";
            strategy.show(message);
        }
        return { finished: true };
    }

    function reset() {
        strategy.prompt = "";
        strategy.answer = "";
        strategy.answerStep = -1;
        strategy.lastTool = "";
    }
}
