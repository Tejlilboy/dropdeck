import QtQuick
import "mocha.js" as Mocha

// One-line text box in the sheet's style (event editor, settings).
Rectangle {
    id: field
    property alias text: input.text
    property alias input: input
    property alias bold: input.font.bold
    property string placeholder
    property bool invalid: false
    signal accepted()
    signal editingFinished()
    implicitHeight: 30
    radius: 8
    color: theme.crust
    border.color: invalid ? Mocha.peach : input.activeFocus ? theme.overlay0 : theme.surface0
    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        color: theme.text
        selectionColor: theme.surface2
        selectedTextColor: theme.text
        activeFocusOnTab: true
        clip: true
        onAccepted: field.accepted()
        onEditingFinished: field.editingFinished()
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text.length === 0
            text: field.placeholder
            color: theme.overlay0
        }
    }
}
