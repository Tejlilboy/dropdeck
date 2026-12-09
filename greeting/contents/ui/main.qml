import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.kde.coreaddons as KCoreAddons

// Top-left panel label: the focused app's name, or "Good evening, Tej" when
// nothing is focused. Replaces the Window Title widget's static placeholder.
PlasmoidItem {
    id: root

    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: "NoBackground"

    property int hour: new Date().getHours()
    Timer {
        interval: 60000; running: true; repeat: true
        onTriggered: root.hour = new Date().getHours()
    }

    KCoreAddons.KUser { id: kuser }
    readonly property string firstName: {
        const full = (kuser.fullName || kuser.loginName || "").trim();
        return full.split(/\s+/)[0];
    }
    readonly property string greeting: {
        const part = hour < 5 ? "Good night"
                   : hour < 12 ? "Good morning"
                   : hour < 17 ? "Good afternoon"
                   : hour < 22 ? "Good evening" : "Good night";
        return firstName ? part + ", " + firstName : part;
    }

    TaskManager.TasksModel { id: tasks }
    readonly property string appName: tasks.activeTask.valid
        ? (tasks.data(tasks.activeTask, TaskManager.AbstractTasksModel.AppName)
           || tasks.data(tasks.activeTask, Qt.DisplayRole) || "")
        : ""
    readonly property bool showingApp: appName !== ""

    fullRepresentation: RowLayout {
        spacing: Kirigami.Units.smallSpacing * 2
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth

        Rectangle {
            visible: !root.showingApp
            Layout.alignment: Qt.AlignVCenter
            width: Kirigami.Units.smallSpacing * 1.5; height: width; radius: width / 2
            color: Kirigami.Theme.highlightColor
        }
        Text {
            id: label
            Layout.alignment: Qt.AlignVCenter
            text: root.showingApp ? root.appName : root.greeting
            color: Kirigami.Theme.textColor
            font.bold: true
            Behavior on text {
                SequentialAnimation {
                    NumberAnimation { target: label; property: "opacity"; to: 0; duration: 90 }
                    PropertyAction {}
                    NumberAnimation { target: label; property: "opacity"; to: 1; duration: 140 }
                }
            }
        }
    }
}
