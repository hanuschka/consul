(function() {
  "use strict";

  App.Studio.Projekt.ProjektStart = {
    initialized: false,

    initialize() {
      if (this.initialized) return;

      const $document = $(document);

      $document.on("click", ".js-projekt-empty-block-trigger", this.createEmptyContentBlock.bind(this));
      $document.on("click", ".js-projekt-template-trigger", this.openTemplateSelector.bind(this));

      this.initialized = true;
    },

    createEmptyContentBlock(e) {
      e.preventDefault();

      App.Studio.ContentBlocks.Crud.addInitialEmptyContentBlock()
    },

    openTemplateSelector(e) {
      e.preventDefault();

      const templateSelector = App.Studio.ContentBlocks.TemplateSelector;

      // The start block sits outside any block, so it takes the page's section.
      templateSelector.openDialog(templateSelector.detectSection(null));
    }
  };
}).call(this);
