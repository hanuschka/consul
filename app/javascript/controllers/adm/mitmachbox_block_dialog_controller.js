import MitmachboxDialogController from "./mitmachbox_dialog_controller"

// The insert-block form uses the same native <dialog> behaviour as the test
// run (open from a trigger found through aria-controls, close, backdrop click)
// under its own identifier, so the two dialogs never share a selector.
export default class extends MitmachboxDialogController {}
