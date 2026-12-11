#!/usr/bin/env bash
# Re-apply local patches to iNiR (3.x layout: modules/ii/...) after `inir update`.
# Idempotent: safe to run repeatedly. Restarts the shell at the end.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
INIR="${INIR_DIR:-$HOME/.config/quickshell/inir}"
cd "$INIR"

# 1. Bar widgets: services + chips + registration
for w in claude-usage:ClaudeUsage ollama-usage:OllamaUsage hermes-sessions:HermesSessions; do
  d=${w%%:*}; n=${w##*:}
  cp "$HERE/$d/inir/$n.qml" "services/$n.qml"
  cp "$HERE/$d/inir/${n}Bar.qml" "modules/ii/bar/${n}Bar.qml"
  grep -q "singleton $n " services/qmldir || echo "singleton $n 1.0 $n.qml" >> services/qmldir
  grep -q "^${n}Bar " modules/ii/bar/qmldir || echo "${n}Bar 1.0 ${n}Bar.qml" >> modules/ii/bar/qmldir
done

python3 - <<'E'
def patch(path, edits):
    s = open(path).read()
    for marker, old, new in edits:
        if marker in s:
            continue
        assert s.count(old) == 1, f"{path}: anchor not found/unique: {old[:50]!r}"
        s = s.replace(old, new)
    open(path, 'w').write(s)

comps = ''.join(f'''    Component {{
        id: {i}Component
        BarGroup {{
            bare: root.isIslands
            {n}Bar {{}}
        }}
    }}
''' for i, n in [('claudeUsage', 'ClaudeUsage'), ('ollamaUsage', 'OllamaUsage'), ('hermesSessions', 'HermesSessions')])

patch('modules/ii/bar/BarContent.qml', [
    ('"claudeUsage": claudeUsageComponent',
     '        "weather": weatherComponent,\n',
     '        "weather": weatherComponent,\n        "claudeUsage": claudeUsageComponent,\n        "ollamaUsage": ollamaUsageComponent,\n        "hermesSessions": hermesSessionsComponent,\n'),
    ('id: claudeUsageComponent',
     '    Component {\n        id: weatherComponent',
     comps + '    Component {\n        id: weatherComponent'),
])

patch('modules/ii/MaterialConfigSchema.qml', [
    ('property JsonObject ollama:',
     '            property bool migrated: false\n        }\n',
     '            property bool migrated: false\n        }\n        property JsonObject ollama: JsonObject { property string host: "http://127.0.0.1:11434" }\n'),
])

# 2. Left sidebar: focus the tab's input field + Ctrl+PgUp/PgDn shortcuts
patch('modules/ii/sidebarLeft/SidebarLeftContent.qml', [
    ('id: focusInputTimer',
     '    function focusActiveItem() {\n        swipeView.currentItem?.forceActiveFocus()\n    }',
     '''    function focusActiveItem() {
        // currentItem is the tab's Loader; focus the loaded tab's input field directly
        const tab = swipeView.currentItem?.item
        const field = tab?.inputField ?? tab?.messageInputField
        if (field) field.forceActiveFocus()
        else swipeView.currentItem?.forceActiveFocus()
    }

    Timer {
        id: focusInputTimer
        interval: 120
        onTriggered: root.focusActiveItem()
    }'''),
    ('focusInputTimer.restart()',
     '        if (currentTab?.id === "ai") Ai.ensureInitialized()\n',
     '        if (currentTab?.id === "ai") Ai.ensureInitialized()\n        // Focus the tab\'s input field so typing works without a click\n        focusInputTimer.restart()\n'),
    ('sequence: "Ctrl+PgDown"',
     '        Keys.onPressed: (event) => {\n            if (event.key === Qt.Key_Escape) {\n                if (root.tabEditMode) {',
     '''        // Text inputs swallow Ctrl+PageUp/Down, so handle tab switching as shortcuts
        Shortcut {
            sequence: "Ctrl+PgDown"
            enabled: GlobalStates.sidebarLeftOpen
            onActivated: swipeView.incrementCurrentIndex()
        }
        Shortcut {
            sequence: "Ctrl+PgUp"
            enabled: GlobalStates.sidebarLeftOpen
            onActivated: swipeView.decrementCurrentIndex()
        }

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) {
                if (root.tabEditMode) {'''),
])
print("patched")
E

# 3. Colour picker: hyprpicker needs ext-image-copy-capture, which niri 26.04 lacks.
mkdir -p "$HOME/.local/bin"
install -m755 "$HERE/color-picker/pick-color.sh" "$HOME/.local/bin/inir-color-pick"
sed -i 's|\["hyprpicker", "-a"\]|["inir-color-pick"]|; s|sleep 0.3; hyprpicker -a|sleep 0.3; inir-color-pick|' \
  modules/ii/bar/UtilButtons.qml services/GlobalActions.qml \
  modules/common/models/quickToggles/ColorPickerToggle.qml modules/shared/regionSelector/RegionSelection.qml
sed -i 's|^        exec hyprpicker -a$|        exec inir-color-pick|' scripts/inir

"$INIR/scripts/inir" restart | tail -1
