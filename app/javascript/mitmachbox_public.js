// The drawn box for the Tafel view of the citizen survey form. The citizen
// pages run on Sprockets and jQuery (App.MitmachboxSurvey), not on this
// bundle, so the box is handed over as a global, with an event for a page
// that loaded the module only after the form script ran.
import { BoxScreen } from "./lib/mitmachbox/box_screen"

window.MitmachboxBoxScreen = BoxScreen
document.dispatchEvent(new CustomEvent("mitmachbox:box-screen-ready"))
