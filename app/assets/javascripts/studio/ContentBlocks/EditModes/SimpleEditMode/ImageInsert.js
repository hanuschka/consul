// Inserts an image from the media library at the caret of a block in simple
// edit mode. The file manager dialog takes focus, so the caret position is
// kept as a placeholder node until a picture is chosen or the dialog closes.
App.Studio.ContentBlocks.SimpleEditMode.ImageInsert = {
  buttonSelector: ".js-content-block-insert-image",
  inlineImageClass: "content-block-inline-image",
  inlineImageStyle: "display:block;max-width:100%;height:auto;",
  placeholder: null,
  enabledButton: null,

  initialize() {
    this.initEventListeners()
  },

  initEventListeners() {
    const $document = $(document);

    $document.on("click", this.buttonSelector, this.handleInsertClick.bind(this))
    $document.on("selectionchange", this.handleSelectionChange.bind(this))
  },

  handleSelectionChange() {
    this.updateButtonStates()
  },

  // selectionchange fires on every caret move, so only the button that was
  // enabled and the one that should be are touched, not every block's.
  updateButtonStates() {
    const button = this.getButtonForCaret()
    const unchanged = button === this.enabledButton && (button === null || !button.disabled)

    if (unchanged) return

    if (this.enabledButton) {
      this.enabledButton.disabled = true
    }

    if (button) {
      button.disabled = false
    }

    this.enabledButton = button
  },

  // Unlocking a toolbar enables all of its buttons, whatever the caret.
  resetButtonStates() {
    $(this.buttonSelector).prop("disabled", true)
    this.enabledButton = null

    this.updateButtonStates()
  },

  getButtonForCaret() {
    const contentBlock = this.getCaretContentBlock()

    if (!contentBlock) return null

    const { contentBlockWrapper } = App.Studio.ContentBlocks.DomHelpers.getContentBlockAndWrapper(contentBlock)

    if (this.isImageLoading(contentBlockWrapper)) return null

    return contentBlockWrapper.querySelector(this.buttonSelector)
  },

  isImageLoading(contentBlockWrapper) {
    const loadingState = App.Studio.ContentBlocks.SimpleEditMode.ImageEdit.contentBlockImageLoadingState

    return loadingState[contentBlockWrapper.dataset.contentBlockId] > 0
  },

  getCaretContentBlock() {
    const selection = window.getSelection()

    if (!selection.rangeCount) return null

    const caretElement = this.getRangeElement(selection.getRangeAt(0))
    const contentBlock = caretElement.closest(".-simple-edit-mode .js-content-block")

    if (!contentBlock) return null

    const nonEditableElement = caretElement.closest('[contenteditable="false"]')

    if (nonEditableElement && contentBlock.contains(nonEditableElement)) return null

    return contentBlock
  },

  getRangeElement(range) {
    const container = range.commonAncestorContainer

    return container.nodeType === Node.ELEMENT_NODE ? container : container.parentNode
  },

  handleInsertClick(e) {
    e.preventDefault()

    const contentBlock = this.getCaretContentBlock()

    if (!contentBlock) return

    const { contentBlockWrapper } = App.Studio.ContentBlocks.DomHelpers.getContentBlockAndWrapper(contentBlock)

    this.removePlaceholder()
    this.placeholder = this.insertPlaceholder(window.getSelection().getRangeAt(0))

    App.Studio.ContentBlocks.SimpleEditMode.FileManagerDialog.openForImages(
      this.handlePictureSelected.bind(this),
      contentBlockWrapper.dataset.contentBlockId,
      contentBlockWrapper,
      this.removePlaceholder.bind(this)
    )
  },

  insertPlaceholder(range) {
    const placeholder = document.createElement("span")
    placeholder.className = "content-block-image-placeholder js-content-block-image-placeholder"
    placeholder.contentEditable = false

    range.collapse(false)
    range.insertNode(placeholder)

    return placeholder
  },

  removePlaceholder() {
    if (!this.placeholder) return

    const parent = this.placeholder.parentNode

    this.placeholder.remove()
    this.placeholder = null

    if (parent) {
      parent.normalize()
    }
  },

  handlePictureSelected(selectedPicture) {
    const placeholder = this.placeholder
    const { contentBlockWrapper } = App.Studio.ContentBlocks.DomHelpers.getContentBlockAndWrapper(placeholder)
    const imagePreload = new Image()

    placeholder.classList.add("-loading")
    this.lockContentBlock(contentBlockWrapper)

    imagePreload.addEventListener(
      "load",
      () => this.insertImage(placeholder, selectedPicture, contentBlockWrapper),
      { once: true }
    )
    imagePreload.addEventListener(
      "error",
      () => this.cancelImageInsert(contentBlockWrapper),
      { once: true }
    )

    imagePreload.src = selectedPicture.custom_thumb_url
  },

  insertImage(placeholder, selectedPicture, contentBlockWrapper) {
    const img = this.buildImage(selectedPicture)

    placeholder.replaceWith(img)
    this.placeholder = null
    this.unlockContentBlock(contentBlockWrapper)

    App.Studio.ContentBlocks.SimpleEditMode.ImageAltEdit.openForImage(img)
  },

  cancelImageInsert(contentBlockWrapper) {
    const imageEdit = App.Studio.ContentBlocks.SimpleEditMode.ImageEdit

    this.removePlaceholder()
    this.unlockContentBlock(contentBlockWrapper)

    App.FlashMessages.showFromTemplate(imageEdit.getLoadFailedToastTemplate())
  },

  buildImage(selectedPicture) {
    const img = document.createElement("img")
    img.className = this.inlineImageClass
    img.setAttribute("style", this.inlineImageStyle)

    App.Studio.ContentBlocks.SimpleEditMode.ImageEdit.setImageSrc(
      img,
      selectedPicture,
      selectedPicture.custom_thumb_url
    )

    return img
  },

  lockContentBlock(contentBlockWrapper) {
    const contentBlockId = contentBlockWrapper.dataset.contentBlockId

    App.Studio.ContentBlocks.SimpleEditMode.ImageEdit.incrementImageLoadingCount(contentBlockId)
    App.Studio.ContentBlocks.SimpleEditMode.toggleLockSaveCancel(contentBlockWrapper, true)
  },

  unlockContentBlock(contentBlockWrapper) {
    const contentBlockId = contentBlockWrapper.dataset.contentBlockId

    App.Studio.ContentBlocks.SimpleEditMode.ImageEdit.releaseImageLoading(
      contentBlockWrapper,
      contentBlockId
    )
  },
}
