import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import Qt5Compat.GraphicalEffects
import Quickshell.Io

PanelWindow {
    id: window
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quote"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"

    // قائمة كل الخطوط المتاحة في النظام
    property var allFonts: Qt.fontFamilies()

    Item {
        id: fullScreenMask
        anchors.fill: parent
    }

    property bool isInteracting: rootRect.isEditing
        || rootRect.isManagingSlideshow
        || rootRect.isPickingFont
        || resizeArea.pressed
        || rotateArea.pressed
        || contextMenu.opened

    mask: Region {
        item: window.isInteracting ? fullScreenMask : rootRect
    }

    // الكيبورد هيشتغل لما تفعل التعديل أو تفتح القائمة أو منتقي الخطوط
    WlrLayershell.keyboardFocus: (rootRect.isEditing
        || rootRect.isManagingSlideshow
        || rootRect.isPickingFont
        || contextMenu.opened)
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    ColorDialog {
        id: colorDialog
        title: "اختر لون النص الأساسي"
        onAccepted: rootRect.customColor = selectedColor
    }
    ColorDialog {
        id: secondaryColorDialog
        title: "اختر اللون الثاني للتدرج"
        onAccepted: rootRect.secondaryColor = selectedColor
    }
    ColorDialog {
        id: bgColorDialog
        title: "اختر لون خلفية النص"
        onAccepted: rootRect.bgColor = selectedColor
    }
    ColorDialog {
        id: shadowColorDialog
        title: "اختر لون الظل"
        onAccepted: rootRect.shadowColor = selectedColor
    }

    FileView {
        id: matugenColorFile
        path: Quickshell.env("HOME") + "/.local/state/quickshell/user/generated/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                let data = JSON.parse(text())
                if (data.primary) {
                    rootRect.matugenColor = data.primary
                }
            } catch (e) {
                console.log("matugen colors.json parse error:", e)
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: rootRect.isEditing || rootRect.isManagingSlideshow || rootRect.isPickingFont
        onClicked: {
            rootRect.isEditing = false
            rootRect.isManagingSlideshow = false
            rootRect.isPickingFont = false
            customInput.focus = false
        }
    }

    Rectangle {
        id: rootRect

        // الأبعاد تتكيف مع العنصر النشط سواء كنا في وضع العرض أو الكتابة
        width: (rootRect.isEditing ? customInput.contentWidth : displayText.contentWidth) + 40
        height: (rootRect.isEditing ? customInput.contentHeight : displayText.contentHeight) + 20
        color: "transparent"
        border.width: rootRect.isEditing ? 1 : 0
        border.color: "#89b4fa"
        radius: 12
        transformOrigin: Item.Center
        x: 100
        y: 100

        property bool isEditing: false
        property bool isManagingSlideshow: false
        property bool isPickingFont: false
        property real customFontSize: 16
        property bool isLocked: false
        property string customColor: "#cdd6f4"
        property string secondaryColor: "#f5c2e7"
        property bool useGradient: false
        property bool useMatugen: false
        property string matugenColor: "#cba6f7"
        property string activeColor: useMatugen ? matugenColor : customColor
        property string customFontFamily: "sans-serif"
        property bool isBold: true
        property bool isItalic: false
        property int customAlignment: Text.AlignRight
        property real customLineHeight: 1.0

        // خلفية خفيفة خلف النص لتحسين وضوحه فوق أي خلفية
        property real bgOpacity: 0.0
        property string bgColor: "#000000"

        // ظل للنص لتحسين وضوحه
        property bool useShadow: false
        property real shadowRadius: 6
        property string shadowColor: "#000000"

        property bool slideshowEnabled: false
        property int slideshowInterval: 5
        property bool randomMode: false
        property string currentDisplayText: "Hello world"
        property string rawSlideshowText: "Hello world\nمرحباً بك\nKeep coding!"
        property var textList: ["Hello world", "مرحباً بك", "Keep coding!"]
        property int currentIndex: 0

        // =====================================================
        //  حفظ واسترجاع الحالة من ملف JSON (بدل QtCore Settings)
        //  الملف: ~/.config/illogical-impulse/sticky-note.json
        //  أي تغيير في الملف من برا (زي Apply للـ preset) بيتقرأ فوراً
        // =====================================================
        property bool stateReady: false

        // لقطة من كل الخصائص اللي عايزين نحفظها
        property string snapshot: JSON.stringify({
            x: x,
            y: y,
            rotation: rotation,
            customFontSize: customFontSize,
            isLocked: isLocked,
            customColor: customColor,
            secondaryColor: secondaryColor,
            useGradient: useGradient,
            useMatugen: useMatugen,
            customFontFamily: customFontFamily,
            isBold: isBold,
            isItalic: isItalic,
            customAlignment: customAlignment,
            customLineHeight: customLineHeight,
            bgOpacity: bgOpacity,
            bgColor: bgColor,
            useShadow: useShadow,
            shadowRadius: shadowRadius,
            shadowColor: shadowColor,
            slideshowEnabled: slideshowEnabled,
            slideshowInterval: slideshowInterval,
            randomMode: randomMode,
            currentDisplayText: currentDisplayText,
            rawSlideshowText: rawSlideshowText
        }, null, 2)

        function applyState(jsonText) {
            try {
                var d = JSON.parse(jsonText)
                var allowed = JSON.parse(rootRect.snapshot)
                for (var k in d) {
                    if (k in allowed) rootRect[k] = d[k]
                }
                var list = rootRect.rawSlideshowText.split("\n").filter(function(v) { return v.trim() !== "" })
                rootRect.textList = list
                if (rootRect.currentIndex >= list.length) rootRect.currentIndex = 0
            } catch (e) {
                console.log("sticky-note state parse error:", e)
            }
        }

        onSnapshotChanged: {
            if (stateReady) saveTimer.restart()
        }

        Timer {
            id: saveTimer
            interval: 500
            repeat: false
            onTriggered: noteFile.setText(rootRect.snapshot)
        }

        FileView {
            id: noteFile
            path: Quickshell.env("HOME") + "/.config/illogical-impulse/sticky-note.json"
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: {
                var t = text()
                // لو الملف نفس الحالة الحالية متعملش حاجة (يمنع الدوران)
                if (t.trim() !== rootRect.snapshot.trim()) rootRect.applyState(t)
                rootRect.stateReady = true
            }
            onLoadFailed: {
                // الملف مش موجود لسه: ابدأ بالقيم الافتراضية واكتبه
                rootRect.stateReady = true
                saveTimer.restart()
            }
        }
        // =====================================================

        Timer {
            id: slideshowTimer
            interval: rootRect.slideshowInterval * 1000
            running: rootRect.slideshowEnabled && !rootRect.isEditing && !rootRect.isManagingSlideshow
            repeat: true
            onTriggered: {
                if (rootRect.textList.length > 0) {
                    if (rootRect.randomMode) {
                        var nextIdx = Math.floor(Math.random() * rootRect.textList.length)
                        rootRect.currentIndex = nextIdx
                    } else {
                        rootRect.currentIndex = (rootRect.currentIndex + 1) % rootRect.textList.length
                    }
                    rootRect.currentDisplayText = rootRect.textList[rootRect.currentIndex]
                }
            }
        }

        HoverHandler { id: hoverHandler }

        // تظهر فقط لو (bgOpacity > 0) خلفية خفيفة خلف النص
        Rectangle {
            id: textBgRect
            anchors.fill: parent
            radius: parent.radius
            color: rootRect.bgColor
            opacity: rootRect.bgOpacity
            visible: rootRect.bgOpacity > 0
            z: -1
        }

        Menu {
            id: contextMenu

            MenuItem {
                text: rootRect.isLocked ? "فك التثبيت" : "تثبيت المكان"
                onTriggered: rootRect.isLocked = !rootRect.isLocked
            }
            MenuSeparator {}

            Menu {
                title: "وضع التدوير (Slideshow)"
                MenuItem {
                    text: "تعديل نصوص التدوير..."
                    onTriggered: {
                        rootRect.isManagingSlideshow = true
                        slideshowTextEdit.text = rootRect.rawSlideshowText
                        slideshowTextEdit.forceActiveFocus()
                    }
                }
                MenuItem {
                    text: rootRect.slideshowEnabled ? "إيقاف التدوير" : "تفعيل التدوير"
                    onTriggered: rootRect.slideshowEnabled = !rootRect.slideshowEnabled
                }
                MenuItem {
                    text: rootRect.randomMode ? "الترتيب: عشوائي" : "الترتيب: بالدور"
                    onTriggered: rootRect.randomMode = !rootRect.randomMode
                }
                MenuItem {
                    text: "تغيير الوقت (" + rootRect.slideshowInterval + " ثانية)"
                    onTriggered: {
                        rootRect.slideshowInterval = rootRect.slideshowInterval === 5 ? 10 :
                            (rootRect.slideshowInterval === 10 ? 30 : 5)
                    }
                }
            }
            MenuSeparator {}

            Menu {
                title: "تنسيق النص"
                MenuItem {
                    text: "مكتبة الخطوط..."
                    onTriggered: {
                        window.allFonts = Qt.fontFamilies()
                        fontSearch.text = ""
                        rootRect.isPickingFont = true
                        fontSearch.forceActiveFocus()
                    }
                }
                Menu {
                    title: "المحاذاة"
                    MenuItem { text: "يمين (Right)"; onTriggered: rootRect.customAlignment = Text.AlignRight; checked: rootRect.customAlignment === Text.AlignRight }
                    MenuItem { text: "وسط (Center)"; onTriggered: rootRect.customAlignment = Text.AlignHCenter; checked: rootRect.customAlignment === Text.AlignHCenter }
                    MenuItem { text: "يسار (Left)"; onTriggered: rootRect.customAlignment = Text.AlignLeft; checked: rootRect.customAlignment === Text.AlignLeft }
                }
                MenuItem { text: rootRect.isBold ? "نص عادي (Normal)" : "نص سميك (Bold)"; onTriggered: rootRect.isBold = !rootRect.isBold }
                MenuItem { text: rootRect.isItalic ? "إلغاء الميلان" : "نص مائل (Italic)"; onTriggered: rootRect.isItalic = !rootRect.isItalic }
                MenuSeparator {}
                MenuItem {
                    contentItem: Row {
                        spacing: 15
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: "تباعد الأسطر:"
                            color: parent.enabled ? "#cdd6f4" : "#7f849c"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        SpinBox {
                            id: lineHeightSpin
                            from: 50
                            to: 300
                            stepSize: 10
                            editable: true
                            value: Math.round(rootRect.customLineHeight * 100)
                            textFromValue: function(value, locale) {
                                return Number(value / 100).toLocaleString(locale, 'f', 1)
                            }
                            valueFromText: function(text, locale) {
                                return Number.fromLocaleString(locale, text) * 100
                            }
                            onValueChanged: {
                                rootRect.customLineHeight = value / 100
                            }
                            WheelHandler {
                                onWheel: (event) => {
                                    if (event.angleDelta.y > 0)
                                        lineHeightSpin.increase()
                                    else
                                        lineHeightSpin.decrease()
                                }
                            }
                        }
                    }
                }
            }
            MenuSeparator {}

            Menu {
                title: "الألوان والتأثيرات"
                MenuItem {
                    text: rootRect.useMatugen ? "نظام Matugen مفعل" : "نظام Matugen معطل"
                    onTriggered: rootRect.useMatugen = !rootRect.useMatugen
                }
                MenuSeparator {}
                MenuItem {
                    text: rootRect.useGradient ? "إلغاء تأثير Gradient" : "تفعيل تأثير Gradient"
                    onTriggered: rootRect.useGradient = !rootRect.useGradient
                }
                MenuItem {
                    text: "اختيار اللون الأساسي..."
                    visible: !rootRect.useMatugen
                    onTriggered: colorDialog.open()
                }
                MenuItem {
                    text: "اختيار لون الـ Gradient..."
                    visible: rootRect.useGradient
                    onTriggered: secondaryColorDialog.open()
                }
                MenuSeparator {}

                Menu {
                    title: "خلفية النص"
                    MenuItem {
                        contentItem: Row {
                            spacing: 15
                            anchors.verticalCenter: parent.verticalCenter
                            Text {
                                text: "شفافية الخلفية:"
                                color: parent.enabled ? "#cdd6f4" : "#7f849c"
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            SpinBox {
                                id: bgOpacitySpin
                                from: 0
                                to: 100
                                stepSize: 5
                                editable: true
                                value: Math.round(rootRect.bgOpacity * 100)
                                textFromValue: function(value, locale) {
                                    return value + "%"
                                }
                                valueFromText: function(text, locale) {
                                    return parseInt(text)
                                }
                                onValueChanged: {
                                    rootRect.bgOpacity = value / 100
                                }
                                WheelHandler {
                                    onWheel: (event) => {
                                        if (event.angleDelta.y > 0)
                                            bgOpacitySpin.increase()
                                        else
                                            bgOpacitySpin.decrease()
                                    }
                                }
                            }
                        }
                    }
                    MenuItem {
                        text: "اختيار لون الخلفية..."
                        onTriggered: bgColorDialog.open()
                    }
                }

                Menu {
                    title: "ظل النص"
                    MenuItem {
                        text: rootRect.useShadow ? "الظل مفعل" : "الظل معطل"
                        onTriggered: rootRect.useShadow = !rootRect.useShadow
                    }
                    MenuItem {
                        contentItem: Row {
                            spacing: 15
                            anchors.verticalCenter: parent.verticalCenter
                            Text {
                                text: "شدة الظل:"
                                color: parent.enabled ? "#cdd6f4" : "#7f849c"
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            SpinBox {
                                id: shadowRadiusSpin
                                from: 0
                                to: 30
                                stepSize: 1
                                editable: true
                                value: Math.round(rootRect.shadowRadius)
                                onValueChanged: {
                                    rootRect.shadowRadius = value
                                }
                                WheelHandler {
                                    onWheel: (event) => {
                                        if (event.angleDelta.y > 0)
                                            shadowRadiusSpin.increase()
                                        else
                                            shadowRadiusSpin.decrease()
                                    }
                                }
                            }
                        }
                    }
                    MenuItem {
                        text: "اختيار لون الظل..."
                        onTriggered: shadowColorDialog.open()
                    }
                }
            }
            MenuSeparator {}

            MenuItem {
                text: "توسيط الويدجت"
                onTriggered: {
                    rootRect.x = (window.width - rootRect.width) / 2
                    rootRect.y = (window.height - rootRect.height) / 2
                }
            }
            MenuItem {
                text: "استعادة الإعدادات الافتراضية"
                onTriggered: {
                    rootRect.customFontSize = 16
                    rootRect.customColor = "#cdd6f4"
                    rootRect.customFontFamily = "sans-serif"
                    rootRect.isBold = true
                    rootRect.isItalic = false
                    rootRect.customAlignment = Text.AlignRight
                    rootRect.customLineHeight = 1.0
                    rootRect.rotation = 0
                    rootRect.useGradient = false
                    rootRect.useMatugen = false
                    rootRect.bgOpacity = 0.0
                    rootRect.bgColor = "#000000"
                    rootRect.useShadow = false
                    rootRect.shadowRadius = 6
                    rootRect.shadowColor = "#000000"
                }
            }
        }

        Rectangle {
            id: slideshowManagerBox
            visible: rootRect.isManagingSlideshow
            anchors.centerIn: parent
            width: 280
            height: 180
            color: "#1e1e2e"
            border.color: "#89b4fa"
            border.width: 2
            radius: 8
            z: 100

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                Text {
                    text: "اكتب نصوص التدوير (كل سطر نص):"
                    color: "#cdd6f4"
                    font.pixelSize: 12
                }
                Rectangle {
                    width: parent.width
                    height: 100
                    color: "#11111b"
                    border.color: "#45475a"
                    radius: 4
                    TextEdit {
                        id: slideshowTextEdit
                        anchors.fill: parent
                        anchors.margins: 5
                        color: "#cdd6f4"
                        font.pixelSize: 14
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                    }
                }
                Row {
                    spacing: 10
                    anchors.horizontalCenter: parent.horizontalCenter
                    Button {
                        text: "حفظ"
                        onClicked: {
                            rootRect.rawSlideshowText = slideshowTextEdit.text
                            rootRect.textList = slideshowTextEdit.text.split("\n").filter(function(v) { return v.trim() !== "" })
                            rootRect.isManagingSlideshow = false
                        }
                    }
                    Button {
                        text: "إلغاء"
                        onClicked: {
                            rootRect.isManagingSlideshow = false
                        }
                    }
                }
            }
        }

        // العنصر المخصص للعرض فقط (يدعم تباعد الأسطر)
        Text {
            id: displayText
            anchors.centerIn: parent
            visible: !(rootRect.useGradient) && !rootRect.isEditing
            text: rootRect.currentDisplayText
            color: rootRect.activeColor
            font.family: rootRect.customFontFamily
            font.pixelSize: Math.round(rootRect.customFontSize)
            font.bold: rootRect.isBold
            font.italic: rootRect.isItalic
            lineHeight: rootRect.customLineHeight
            lineHeightMode: Text.ProportionalHeight
            horizontalAlignment: rootRect.customAlignment
            verticalAlignment: Text.AlignVCenter
            layer.enabled: rootRect.useShadow
            layer.effect: DropShadow {
                radius: rootRect.shadowRadius
                samples: 16
                color: rootRect.shadowColor
                horizontalOffset: 2
                verticalOffset: 2
            }
        }

        // العنصر المخصص للكتابة والتعديل (يظهر فقط عند التعديل)
        TextEdit {
            id: customInput
            anchors.centerIn: parent
            visible: rootRect.isEditing
            text: rootRect.currentDisplayText
            color: rootRect.activeColor
            font.family: rootRect.customFontFamily
            font.pixelSize: Math.round(rootRect.customFontSize)
            font.bold: rootRect.isBold
            font.italic: rootRect.isItalic
            horizontalAlignment: rootRect.customAlignment
            verticalAlignment: TextEdit.AlignVCenter
            selectByMouse: true
            onActiveFocusChanged: {
                if (!activeFocus && rootRect.isEditing) {
                    rootRect.isEditing = false
                    rootRect.currentDisplayText = customInput.text
                }
            }
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (event.modifiers & Qt.ShiftModifier) { return; }
                    else {
                        rootRect.isEditing = false
                        customInput.focus = false
                        rootRect.currentDisplayText = customInput.text
                        event.accepted = true
                    }
                }
                if (event.key === Qt.Key_Escape) {
                    rootRect.isEditing = false
                    customInput.focus = false
                    event.accepted = true
                }
            }
        }

        LinearGradient {
            anchors.fill: displayText
            source: displayText
            visible: rootRect.useGradient && !rootRect.isEditing
            gradient: Gradient {
                GradientStop { position: 0.0; color: rootRect.activeColor }
                GradientStop { position: 1.0; color: rootRect.secondaryColor }
            }
        }

        MouseArea {
            id: dragArea
            anchors.fill: parent
            anchors.rightMargin: 15; anchors.bottomMargin: 15; anchors.leftMargin: 15
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: !rootRect.isEditing && !rootRect.isManagingSlideshow && !rootRect.isPickingFont
            drag.target: rootRect.isLocked ? null : rootRect
            drag.axis: Drag.XAndYAxis
            onClicked: (mouse) => { if (mouse.button === Qt.RightButton) contextMenu.popup() }
            onDoubleClicked: (mouse) => {
                if (mouse.button === Qt.LeftButton && !rootRect.isLocked) {
                    customInput.text = rootRect.currentDisplayText // مزامنة النص قبل التعديل
                    rootRect.isEditing = true
                    customInput.forceActiveFocus()
                    customInput.selectAll()
                }
            }
        }

        Item {
            id: resizeHandle
            width: 15; height: 15
            anchors.right: parent.right; anchors.bottom: parent.bottom
            opacity: (hoverHandler.hovered && !rootRect.isEditing && !rootRect.isLocked && !rootRect.isManagingSlideshow && !rootRect.isPickingFont) ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            visible: opacity > 0

            Canvas {
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.fillStyle = "#89b4fa";
                    ctx.beginPath();
                    ctx.moveTo(width, 0); ctx.lineTo(width, height); ctx.lineTo(0, height);
                    ctx.closePath(); ctx.fill();
                }
            }
            MouseArea {
                id: resizeArea
                anchors.fill: parent
                cursorShape: Qt.SizeFDiagCursor
                property real pressX: 0
                property real initialFontSize: 16
                onPressed: (mouse) => {
                    let mapped = mapToItem(null, mouse.x, mouse.y)
                    pressX = mapped.x
                    initialFontSize = rootRect.customFontSize
                }
                onPositionChanged: (mouse) => {
                    if (mouse.buttons & Qt.LeftButton) {
                        let mapped = mapToItem(null, mouse.x, mouse.y)
                        let delta = mapped.x - pressX
                        let rawSize = Math.max(10, Math.min(150, initialFontSize + delta * 0.3))
                        if (mouse.modifiers & Qt.ShiftModifier) {
                            rootRect.customFontSize = Math.round(rawSize / 5) * 5
                        } else {
                            rootRect.customFontSize = rawSize
                        }
                    }
                }
            }
        }

        Item {
            id: rotateHandle
            width: 15; height: 15
            anchors.left: parent.left; anchors.bottom: parent.bottom
            opacity: (hoverHandler.hovered && !rootRect.isEditing && !rootRect.isLocked && !rootRect.isManagingSlideshow && !rootRect.isPickingFont) ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            visible: opacity > 0

            Canvas {
                anchors.fill: parent
                onPaint: {
                    var ctx = getContext("2d");
                    ctx.fillStyle = "#a6e3a1";
                    ctx.beginPath();
                    ctx.arc(width / 2, height / 2, width / 2, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
            MouseArea {
                id: rotateArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                property real initialAngle: 0
                property real initialRotation: 0
                onPressed: (mouse) => {
                    let center = rootRect.mapToItem(null, rootRect.width / 2, rootRect.height / 2)
                    let m = mapToItem(null, mouse.x, mouse.y)
                    initialAngle = Math.atan2(m.y - center.y, m.x - center.x) * 180 / Math.PI
                    initialRotation = rootRect.rotation
                }
                onPositionChanged: (mouse) => {
                    if (mouse.buttons & Qt.LeftButton) {
                        let center = rootRect.mapToItem(null, rootRect.width / 2, rootRect.height / 2)
                        let m = mapToItem(null, mouse.x, mouse.y)
                        let currentAngle = Math.atan2(m.y - center.y, m.x - center.x) * 180 / Math.PI
                        let rawRotation = initialRotation + (currentAngle - initialAngle)
                        if (mouse.modifiers & Qt.ShiftModifier) {
                            rootRect.rotation = Math.round(rawRotation / 15) * 15
                        } else {
                            rootRect.rotation = rawRotation
                        }
                    }
                }
            }
        }
    }

    // منتقي الخطوط: ابن مباشر للـ window (مش جوه rootRect) عشان ميتدورش مع الويدجت
    Rectangle {
        id: fontPickerBox
        visible: rootRect.isPickingFont
        anchors.centerIn: parent
        width: 300
        height: 360
        color: "#1e1e2e"
        border.color: "#89b4fa"
        border.width: 2
        radius: 8
        z: 100

        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            TextField {
                id: fontSearch
                width: parent.width
                placeholderText: "ابحث عن خط..."
                Keys.onEscapePressed: rootRect.isPickingFont = false
            }

            ListView {
                id: fontList
                width: parent.width
                height: parent.height - fontSearch.height - closeBtn.height - 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                model: window.allFonts.filter(f => f.toLowerCase().indexOf(fontSearch.text.toLowerCase()) !== -1)
                delegate: ItemDelegate {
                    width: ListView.view.width
                    text: modelData
                    font.family: modelData
                    font.pixelSize: 15
                    highlighted: modelData === rootRect.customFontFamily
                    onClicked: rootRect.customFontFamily = modelData
                }
            }

            Button {
                id: closeBtn
                text: "تم"
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: rootRect.isPickingFont = false
            }
        }
    }
}
