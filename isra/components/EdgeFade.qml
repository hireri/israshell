import QtQuick

ShaderEffect {
    property real fadeL: 0
    property real fadeR: 0
    property real w: width
    fragmentShader: Qt.resolvedUrl("../shaders/edgeFade.frag.qsb")
}
