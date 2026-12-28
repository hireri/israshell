import QtQuick

Item {
    id: root

    property real fade: 24
    property Flickable target: (parent as Flickable) ?? (parent?.parent as Flickable)
    readonly property bool active: target !== null && (target.contentWidth > target.width + 1 || target.contentHeight > target.height + 1)

    visible: false

    Binding {
        target: root.target
        property: "layer.enabled"
        value: root.active
        when: root.target !== null
    }

    Binding {
        target: root.target
        property: "layer.effect"
        value: fadeComp
        when: root.target !== null
    }

    Component {
        id: fadeComp
        EdgeFade {
            target: root.target
            fade: root.fade
        }
    }
}
