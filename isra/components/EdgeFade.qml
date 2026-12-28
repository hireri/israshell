import QtQuick

ShaderEffect {
    id: root

    property Flickable target: null
    property real fade: 24

    property real fadeL: target && target.contentWidth > target.width + 1
        ? fade * Math.max(0, Math.min(1, (target.contentX - target.originX) / fade))
        : 0
    property real fadeR: target && target.contentWidth > target.width + 1
        ? fade * Math.max(0, Math.min(1, (target.originX + target.contentWidth - target.width - target.contentX) / fade))
        : 0
    property real fadeT: target && target.contentHeight > target.height + 1
        ? fade * Math.max(0, Math.min(1, (target.contentY - target.originY) / fade))
        : 0
    property real fadeB: target && target.contentHeight > target.height + 1
        ? fade * Math.max(0, Math.min(1, (target.originY + target.contentHeight - target.height - target.contentY) / fade))
        : 0

    property real w: width
    property real h: height
    fragmentShader: Qt.resolvedUrl("../shaders/edgeFade.frag.qsb")
}
