import qs.modules.common
import QtQuick;

/**
 * A booru response.
 */
QtObject {
    property string provider
    property var tags
    property var page
    property var images
    property string message
    // kpopping: what infinite scroll and the header's chips need
    property string entityKey: "" // the match asked for ("" = the bridge's best)
    property var entity: null
    property var candidates: []
    property var related: []
    property bool more: false
    property int offset: 0        // where this card's photos end in the bridge's list
    property int total: -1        // photos in that list (-1: the search failed)
    property int bridgePages: 1
}
