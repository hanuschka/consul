(function() {
  "use strict";

  // Behaviour of the sheet form for contributions (UserResources::FormComponent):
  // title counter, live preview tile, checklist of the required entries, image
  // card, one drop zone per upload field and the error line at each field.
  // Every sentence comes from the server (data-sheet-texts).
  App.UserResourcesSheetForm = {
    FIELD_ORDER: ["title", "description", "labels", "sentiment", "category", "map", "terms"],
    DESKTOP_QUERY: "(min-width: 851px)",
    SCROLLED_AFTER: 80,
    PREVIEW_LENGTH: 150,
    // The crop of the map in the preview tile. Size, zoom and centre follow
    // MapLocations::CardImageService, which builds the image of the saved card.
    MAP_WIDTH: 590,
    MAP_HEIGHT: 355,
    MAP_ZOOM: 16,
    MAP_TILE_SIZE: 256,
    MAP_BACKGROUND: "#e9ecef",
    MAP_DELAY: 300,

    initialize: function() {
      this.root = document.querySelector(".js-sheet-form");

      if (!this.root) {
        document.body.classList.remove("dt-scrolled");
        return;
      }

      this.form = this.root.querySelector("form");
      this.texts = JSON.parse(this.root.dataset.sheetTexts);
      this.errors = {};
      this.editor = null;
      this.pendingImageFile = null;
      this.pendingDocumentFiles = [];

      this.bindTitle();
      this.bindDescription();
      this.bindChoices();
      this.bindImage();
      this.bindDocuments();
      this.bindDropZones();
      this.bindChecklist();
      this.bindSide();
      this.bindOtherFields();
      this.bindBehalf();
      this.bindVideo();
      this.bindPlace();
      this.bindDocument();

      this.readRenderedErrors();
      this.refresh();
      this.updateScrolled();

      // A page that comes back from the server with errors leads to them too.
      if (Object.keys(this.errors).length) {
        this.leadToErrors(this.errors);
      }
    },

    controls: function(form) {
      return Boolean(this.root && form && this.form === form && document.contains(form));
    },

    field: function(name) {
      return this.root.querySelector('[data-sheet-field="' + name + '"]');
    },

    // --- Title -----------------------------------------------------------

    bindTitle: function() {
      this.title = this.root.querySelector(".js-sheet-title");
      this.titleCounter = this.root.querySelector(".js-sheet-title-counter");

      if (!this.title) {
        return;
      }

      this.title.addEventListener("input", () => {
        this.updateTitleCounter();
        this.growTitle();
        this.revalidate("title");
        this.refresh();
      });

      this.updateTitleCounter();
      this.growTitle();
    },

    titleValue: function() {
      return this.title ? this.title.value.trim() : "";
    },

    updateTitleCounter: function() {
      if (this.titleCounter) {
        this.titleCounter.textContent = this.title.value.length + " / " + this.title.maxLength;
      }
    },

    // Browsers without field-sizing need the height set by hand.
    growTitle: function() {
      if (window.CSS && CSS.supports("field-sizing", "content")) {
        return;
      }

      this.title.style.height = "auto";
      this.title.style.height = this.title.scrollHeight + 2 + "px";
    },

    // --- Description -----------------------------------------------------

    bindDescription: function() {
      this.description = this.root.querySelector(".js-sheet-description");
      this.descriptionCounter = this.root.querySelector(".js-sheet-description-counter");

      if (!this.description) {
        return;
      }

      this.description.addEventListener("input", () => this.descriptionChanged());
      this.waitForEditor(100);
    },

    // The editor is created asynchronously after the page has loaded.
    waitForEditor: function(attemptsLeft) {
      const editors = (App.HTMLEditor && App.HTMLEditor.instances) || {};
      const editor = editors[this.description.id];

      if (editor && editor.sourceElement === this.description) {
        this.editorReady(editor);
        return;
      }

      if (attemptsLeft > 0 && document.contains(this.description)) {
        window.setTimeout(() => this.waitForEditor(attemptsLeft - 1), 150);
      }
    },

    editorReady: function(editor) {
      this.editor = editor;
      editor.model.document.on("change:data", () => this.descriptionChanged());

      if (this.errors.description) {
        this.markInvalid("description", true);
      }

      this.updateDescriptionCounter();
      this.refresh();
    },

    descriptionChanged: function() {
      this.updateDescriptionCounter();
      this.revalidate("description");
      this.refresh();
    },

    // Counted the way the server counts on save: text only, without spaces
    // and line breaks; the server measures &, < and > in their escaped form.
    updateDescriptionCounter: function() {
      if (!this.descriptionCounter) {
        return;
      }

      const max = parseInt(this.descriptionCounter.dataset.max, 10);
      const length = this.descriptionText()
        .replace(/[\n\r \u202F\u00A0\u2000\u2001\u2003]/g, "")
        .replace(/&/g, "&amp;")
        .replace(/[<>]/g, "&lt;")
        .length;

      this.descriptionCounter.textContent = length + " / " + max;
      this.descriptionCounter.classList.toggle("dt-over", length > max);
    },

    descriptionText: function() {
      const holder = document.createElement("div");

      holder.innerHTML = this.editor ? this.editor.getData() : (this.description ? this.description.value : "");

      return holder.textContent.replace(/\s+/g, " ").trim();
    },

    // --- Topics, sentiment, category, consent ----------------------------

    bindChoices: function() {
      ["labels", "sentiment", "category", "terms"].forEach((name) => {
        const wrapper = this.field(name);

        if (wrapper) {
          wrapper.addEventListener("change", () => {
            this.revalidate(name);
            this.refresh();
          });
        }
      });

      // Every choice of chips (category, subcategory, who carries it out): the
      // mark follows the choice, a category can warn, a subcategory belongs to
      // its category and a choice can bring in a field of its own.
      this.root.querySelectorAll(".js-sheet-choice-chips").forEach((group) => {
        group.addEventListener("change", (event) => {
          this.markChosenChips(group);

          if (event.target.dataset.warningPopup) {
            this.openWarning(event.target.dataset.warningPopup);
          }

          this.refreshCategoryWarnings();
          this.refreshDependentChoices();
        });
      });

      this.refreshDependentChoices();
    },

    markChosenChips: function(group) {
      group.querySelectorAll("label").forEach((label) => {
        const input = document.getElementById(label.htmlFor);

        label.classList.toggle("marked", Boolean(input && input.checked));
      });
    },

    // The window of a category that warns (Shared::GateWindowComponent); App.DtWindow
    // closes it.
    openWarning: function(id) {
      App.DtWindow.open(document.getElementById(id));
    },

    // The warning of the chosen category stays below the categories.
    refreshCategoryWarnings: function() {
      const chosen = this.root.querySelector(".js-sheet-category-choice input[type='radio']:checked");

      this.root.querySelectorAll(".js-category-warning").forEach((warning) => {
        warning.hidden = !(chosen && chosen.value === warning.dataset.categoryId);
      });
    },

    refreshDependentChoices: function() {
      this.refreshSubcategories();

      this.root.querySelectorAll(".js-sheet-reveal[data-reveal-when]").forEach((part) => {
        const trigger = document.getElementById(part.dataset.revealWhen);

        part.hidden = !(trigger && trigger.checked);
      });
    },

    // A report offers only the subcategories of the category it is in; a
    // subcategory of another category is let go.
    refreshSubcategories: function() {
      const group = this.root.querySelector(".js-sheet-subcategories");

      if (!group) {
        return;
      }

      const category = this.root.querySelector('[data-sheet-field="category"] input:checked');
      let offered = 0;

      group.querySelectorAll("input[type=radio]").forEach((input) => {
        const label = group.querySelector('label[for="' + input.id + '"]');
        const fits = Boolean(category) && input.dataset.categoryId === category.value;

        input.hidden = !fits;
        input.disabled = !fits;

        if (label) {
          label.hidden = !fits;
        }

        if (!fits && input.checked) {
          input.checked = false;
        }

        offered += fits ? 1 : 0;
      });

      group.hidden = offered === 0;
      this.markChosenChips(group);
    },

    checkedIn: function(name) {
      const wrapper = this.field(name);

      return Boolean(wrapper && wrapper.querySelector("input:checked"));
    },

    chosenSentiment: function() {
      const wrapper = this.field("sentiment");
      const input = wrapper && wrapper.querySelector("input:checked");

      return input ? wrapper.querySelector('label[for="' + input.id + '"]') : null;
    },

    // Fields that are only checked on the server lose their message as soon as
    // the citizen changes them.
    bindOtherFields: function() {
      ["video", "documents"].forEach((name) => {
        const wrapper = this.field(name);

        if (wrapper) {
          wrapper.addEventListener("input", () => this.clearError(name));
          wrapper.addEventListener("change", () => this.clearError(name));
        }
      });
    },

    // --- Filing for somebody else ----------------------------------------

    // Staff can name the person a contribution is filed for. The name stands in
    // the head of the card, so it is still seen when the card is closed, and on
    // the preview tile, which names whoever the published card will name.
    bindBehalf: function() {
      const card = this.root.querySelector(".js-sheet-behalf");

      if (this.behalfWidth) {
        this.behalfWidth.removeEventListener("change", this.placeBehalf);
        this.behalfWidth = null;
      }

      if (!card) {
        return;
      }

      // The card is the last one of the side column. A narrow window has no
      // side column: there it stands in the sheet, before the consent.
      const side = card.parentElement;
      const slot = this.root.querySelector(".js-sheet-behalf-slot");

      this.behalfWidth = window.matchMedia("(max-width: 850px)");
      this.placeBehalf = () => (this.behalfWidth.matches ? slot : side).appendChild(card);
      this.behalfWidth.addEventListener("change", this.placeBehalf);
      this.placeBehalf();

      card.querySelector(".js-sheet-behalf-name").addEventListener("input", (event) => {
        this.refreshBehalf(card, event.target.value.trim());
      });
      card.querySelector(".js-sheet-behalf-email").addEventListener("input", (event) => {
        this.clearBehalfError(event.target);
      });
    },

    refreshBehalf: function(card, name) {
      const summary = card.querySelector(".js-sheet-behalf-summary");
      const author = this.root.querySelector(".js-sheet-preview-author");
      const initial = this.root.querySelector(".js-sheet-preview-initial");

      summary.textContent = name;
      summary.hidden = name === "";

      if (author && initial) {
        author.textContent = name || author.dataset.own;
        initial.textContent = name ? name.charAt(0).toUpperCase() : initial.dataset.own;
      }
    },

    // The server judges the address; its message goes as soon as the address changes.
    clearBehalfError: function(input) {
      const line = input.parentElement.querySelector(".dt-error-text");

      if (!line) {
        return;
      }

      this.describe(input, line.id, false);
      input.classList.remove("dt-invalid");
      line.remove();
    },

    // --- Video -----------------------------------------------------------

    // The link is entered inside the frame and, once added, stands there as a
    // chip like a document does. The link field stays the one that is sent, so
    // a link that was typed but never added still arrives. Nothing is asked of
    // YouTube or Vimeo.
    bindVideo: function() {
      this.video = this.field("video");
      this.videoInput = this.video ? this.video.querySelector(".js-sheet-video-input") : null;

      if (!this.videoInput) {
        return;
      }

      this.video.querySelector(".js-sheet-video-add").addEventListener("click", () => this.addVideo());
      this.video.querySelector(".js-sheet-video-remove").addEventListener("click", () => this.removeVideo());

      // Enter adds the video instead of sending the whole form.
      this.videoInput.addEventListener("keydown", (event) => {
        if (event.key === "Enter") {
          event.preventDefault();
          this.addVideo();
        }
      });
    },

    // Which provider a link belongs to, by the patterns of the model's own check.
    videoProvider: function(link) {
      const patterns = this.texts.video.patterns;

      return ["vimeo", "youtube"].find((name) => new RegExp(patterns[name]).test(link)) || null;
    },

    // Only a web address becomes a link to follow: the check of the model also
    // lets other kinds of addresses through.
    videoAddress: function(link) {
      const full = /^[a-z][a-z0-9+.-]*:/i.test(link) ? link : "https://" + link;

      return /^https?:\/\//i.test(full) ? full : null;
    },

    addVideo: function() {
      const link = this.videoInput.value.trim();
      const provider = this.videoProvider(link);

      // Nothing entered yet: the button leads into the field.
      if (link === "") {
        this.videoInput.focus();
        return;
      }

      if (!provider) {
        this.setError("video", this.texts.errors.video_invalid);
        this.videoInput.focus();
        return;
      }

      const watch = this.video.querySelector(".js-sheet-video-watch");
      const address = this.videoAddress(link);

      this.clearError("video");
      this.videoInput.value = link;
      this.video.querySelector(".js-sheet-video-provider").textContent = this.texts.video.names[provider];
      this.video.querySelector(".js-sheet-video-link").textContent =
        link.replace(/^https?:\/\//i, "").replace(/^www\./i, "").replace(/\/$/, "");
      watch.hidden = !address;
      watch.setAttribute("href", address || "#");
      this.video.classList.add("dt-has-video");
      this.sayVideo(this.fill(this.texts.video.added, { name: this.texts.video.names[provider] }));

      // The button is gone now; the focus goes on to what took its place.
      (address ? watch : this.video.querySelector(".js-sheet-video-remove")).focus();
    },

    removeVideo: function() {
      this.videoInput.value = "";
      this.video.classList.remove("dt-has-video");
      this.clearError("video");
      this.sayVideo(this.texts.video.removed);
      this.videoInput.focus();
    },

    sayVideo: function(text) {
      this.video.querySelector(".js-sheet-video-status").textContent = text;
    },

    // --- Image -----------------------------------------------------------

    bindImage: function() {
      this.image = this.root.querySelector(".js-sheet-image");

      if (!this.image) {
        return;
      }

      this.uploader = this.image.querySelector(".js-direct-image-upload");
      this.imageInput = this.image.querySelector(".js-direct-image-upload--input");
      this.imageChosen = this.image.classList.contains("dt-has-image");
      this.storedImage = this.storedImageId() && this.imageChosen ? {
        url: this.image.querySelector(".js-sheet-image-large").getAttribute("src"),
        name: this.image.querySelector(".js-sheet-image-name").textContent
      } : null;

      $(this.image).on("fileuploaddone", (event, data) => {
        this.imageChosen = true;
        this.markStoredImage(false);
        this.image.querySelector(".js-sheet-image-large").src = data.result.attachment_url;
        this.image.querySelector(".js-sheet-image-name").textContent = data.result.filename;
        this.image.classList.add("dt-has-image");
        this.clearError("image");
        this.refresh();
        this.image.querySelector(".js-sheet-image-replace").focus();
      });

      $(this.image).on("fileuploadfail", (event, data) => {
        const response = data.jqXHR && data.jqXHR.responseJSON;

        // A failed upload changes nothing on the server. The uploader forgets a
        // freshly chosen image; a stored one still stands and is shown again.
        this.image.classList.remove("dt-replacing");

        if (this.storedImageStands()) {
          this.image.querySelector(".js-sheet-image-large").src = this.storedImage.url;
          this.image.querySelector(".js-sheet-image-name").textContent = this.storedImage.name;
          this.imageChosen = true;
          this.image.classList.add("dt-has-image");
        } else {
          this.imageChosen = false;
          this.image.classList.remove("dt-has-image");
        }

        this.setError("image", (response && response.errors) || this.texts.errors.general);
        this.refresh();
      });

      // Removing a stored image hides the uploader's inputs; the next upload
      // needs them again for its progress bar.
      $(this.uploader).on("cocoon:after-remove", (event, inputs) => $(inputs).show());

      // The card stays in place while the citizen decides and while the new
      // file is on its way; the new image then takes the place of the old one.
      this.image.querySelector(".js-sheet-image-replace").addEventListener("click", () => {
        this.image.classList.add("dt-replacing");
        this.openImageChooser();
      });

      $(this.image).on("fileuploadadd", () => {
        this.image.classList.remove("dt-replacing");
        this.image.classList.add("dt-uploading");
        this.image.setAttribute("aria-busy", "true");
      });

      $(this.image).on("fileuploadalways", () => {
        this.image.classList.remove("dt-uploading");
        this.image.removeAttribute("aria-busy");
      });

      this.image.querySelector(".js-sheet-image-remove").addEventListener("click", () => {
        this.removeImage();
      });

      this.image.querySelectorAll(".js-direct-image-upload--cancel-confirmation").forEach((link) => {
        link.addEventListener("click", () => {
          this.pendingImageFile = null;
          this.image.classList.remove("dt-replacing");
          this.image.classList.toggle("dt-has-image", this.imageChosen);
          this.focusLater(this.imageChosen ? ".js-sheet-image-replace" : ".dt-upload-button");
        });
      });

      // The uploader opens the copyright notice itself when its field is
      // clicked; the focus follows to the button that goes on from there.
      this.uploader.addEventListener("click", (event) => {
        if (event.target.closest(".js-direct-image-upload--file-attach-area")) {
          this.focusLater(".js-direct-image-upload--confirm-button");
        }
      });

      // A dropped file waits for the copyright notice like a chosen one does.
      this.uploader.addEventListener("click", (event) => {
        if (!event.target.closest(".js-direct-image-upload--confirm-button")) {
          return;
        }

        this.image.classList.remove("dt-replacing");

        if (this.pendingImageFile) {
          event.preventDefault();
          event.stopPropagation();
          this.uploadPendingImage();
        }
      }, true);
    },

    openImageChooser: function() {
      const confirmation = this.uploader.querySelector(".js-direct-image-upload--confirmation-step");

      if (confirmation) {
        this.uploader.classList.add("-confirmation-pending");
        confirmation.querySelector(".js-direct-image-upload--confirm-button").focus();
      } else {
        this.imageInput.click();
      }
    },

    // After the uploader's own handlers have shown or hidden the notice.
    focusLater: function(selector) {
      window.setTimeout(() => {
        const target = this.image.querySelector(selector);

        if (target && target.offsetParent !== null) {
          target.focus();
        }
      }, 0);
    },

    uploadPendingImage: function() {
      const file = this.pendingImageFile;

      this.pendingImageFile = null;
      this.uploader.classList.remove("-confirmation-pending");
      $(this.imageInput).fileupload("add", { files: [file] });
    },

    // The server keeps a stored image until the form is saved, so the form says
    // itself what becomes of it. Cocoon's own mark sits next to its link, which
    // an upload replaces: the mark is set here, wherever it is.
    storedImageId: function() {
      const id = this.uploader.querySelector(".js-direct-image-upload--id");

      return id && id.value ? id : null;
    },

    markStoredImage: function(remove) {
      const id = this.storedImageId();

      if (!id) {
        return;
      }

      let mark = this.uploader.querySelector("input[name$='[_destroy]']");

      if (!mark) {
        mark = document.createElement("input");
        mark.type = "hidden";
        mark.name = id.name.replace(/\[id\]$/, "[_destroy]");
        id.after(mark);
      }

      mark.value = remove ? "1" : "0";
    },

    storedImageStands: function() {
      const mark = this.uploader.querySelector("input[name$='[_destroy]']");

      return Boolean(this.storedImage && this.storedImageId() && !(mark && mark.value === "1"));
    },

    // A stored image is marked for removal by cocoon, a freshly uploaded one by
    // the uploader. The "dynamic" link of an empty uploader would take the file
    // input out of the page, so it is never followed.
    removeImage: function() {
      const removeLink = this.uploader.querySelector(".action-remove a.delete");

      if (removeLink && !removeLink.classList.contains("dynamic")) {
        removeLink.click();
      }

      this.markStoredImage(true);
      this.uploader.querySelector(".js-direct-image-upload--cached-attachment").value = "";
      this.imageChosen = false;
      this.image.classList.remove("dt-has-image");
      this.refresh();

      const button = this.image.querySelector(".dt-upload-button");

      if (button) {
        button.focus();
      }
    },

    // --- Documents -------------------------------------------------------

    bindDocuments: function() {
      this.documents = this.root.querySelector(".js-sheet-documents");

      if (!this.documents) {
        return;
      }

      this.documentRows = this.documents.querySelector("#nested-documents");
      this.documentsDrop = this.documents.querySelector(".js-sheet-documents-drop");

      // The row is added by cocoon; the file dialog opens right away so that
      // adding a document stays one step.
      $(this.documentRows).on("cocoon:after-insert", (event, row) => {
        const input = $(row).find("input[type=file]")[0];
        const file = this.pendingDocumentFiles.shift();

        this.ownDropZone(input);

        if (file) {
          // A dropped file shows its name right away, like a chosen one.
          $(row).find("p.file-name").text(file.name);
          $(input).fileupload("add", { files: [file] });
        } else {
          // The row stays out of sight until the citizen has chosen the file.
          $(row)[0].dataset.sheetWaiting = "true";
          input.addEventListener("cancel", () => this.removeEmptyDocument($(row)[0]));
          input.click();
        }

        this.updateDocuments();
      });

      // The row shows up with its file, so the field follows the upload.
      $(this.documentRows).on("fileuploadchange fileuploadadd fileuploaddone", () => {
        window.setTimeout(() => this.updateDocuments(), 0);
      });

      // Not every browser says that the file dialog was closed without a file.
      this.documents.querySelector("#new_document_link")
        .addEventListener("click", () => this.clearWaitingDocuments(), true);
      this.form.addEventListener("submit", () => this.clearWaitingDocuments(), true);

      $(this.documentRows).on("cocoon:after-remove", () => this.updateDocuments());

      // A file the server turns down does not stay behind as an empty row.
      $(this.documentRows).on("fileuploadfail", (event, data) => {
        const row = event.target.closest(".document");
        const name = data && data.files && data.files[0] ? data.files[0].name : "";

        window.setTimeout(() => this.rejectDocument(row, name), 0);
      });

      this.documentRows.addEventListener("click", (event) => {
        if (event.target.closest("a.remove-cached-attachment")) {
          window.setTimeout(() => this.updateDocuments(), 0);
        }
      });

      this.updateDocuments();
    },

    removeEmptyDocument: function(row) {
      const cached = row.querySelector("input[name$='[cached_attachment]']");
      const removeLink = row.querySelector(".action-remove a");

      if (cached && cached.value === "" && removeLink) {
        removeLink.click();
      }
    },

    // The row goes, the reason stands as the red line of the field. The
    // uploader has taken the bin away from a failed row; the row is a fresh
    // one, nothing is stored for it.
    rejectDocument: function(row, name) {
      if (row) {
        row.remove();
      }

      this.updateDocuments();
      this.setError("documents", this.fill(this.documents.dataset.uploadFailedText, { name: name }));

      // Nothing was sent and no field took the focus, so the line speaks up itself.
      this.documents.querySelectorAll(".dt-error-text").forEach((line) => line.setAttribute("role", "alert"));
    },

    clearWaitingDocuments: function() {
      this.documentRows.querySelectorAll(".document[data-sheet-waiting]").forEach((row) => {
        if (!this.documentFilled(row)) {
          row.remove();
        }
      });
    },

    // A document counts once it has its file and was not taken out again.
    documentFilled: function(row) {
      const name = row.querySelector("p.file-name");

      return row.style.display !== "none" && !!name && name.textContent.trim() !== "";
    },

    documentCount: function() {
      return Array.from(this.documentRows.querySelectorAll(".document"))
        .filter((row) => this.documentFilled(row)).length;
    },

    updateDocuments: function() {
      const count = this.documentCount();
      const max = parseInt(this.documentRows.dataset.maxDocumentsAllowed, 10);

      this.documents.classList.toggle("dt-has-documents", count > 0);
      this.documents.classList.toggle("dt-documents-full", count >= max);
      this.documents.querySelector("#max-documents-notice").classList.toggle("hide", count < max);
    },

    addDroppedDocuments: function(files) {
      const max = parseInt(this.documentRows.dataset.maxDocumentsAllowed, 10);
      const free = Math.max(max - this.documentCount(), 0);
      const link = this.documents.querySelector("#new_document_link");

      Array.from(files).slice(0, free).forEach((file) => {
        this.pendingDocumentFiles.push(file);
        link.click();
      });
    },

    // --- Drop zones ------------------------------------------------------

    // The uploaders accept a drop anywhere on the page by default. Each one
    // only listens on its own field here, and the field says so while a file
    // is dragged over it.
    bindDropZones: function() {
      this.form.querySelectorAll("input[type=file]").forEach((input) => this.ownDropZone(input));

      const imageZone = this.root.querySelector(".js-sheet-image-drop");

      if (imageZone) {
        this.makeDropZone(imageZone, (files) => {
          this.pendingImageFile = files[0];
          this.openImageChooser();
        });
      }

      if (this.documentsDrop) {
        this.makeDropZone(this.documentsDrop, (files) => this.addDroppedDocuments(files));
      }
    },

    ownDropZone: function(input) {
      if (input && $(input).data("blueimpFileupload")) {
        $(input).fileupload("option", "dropZone", null);
      }
    },

    makeDropZone: function(zone, onDrop) {
      const title = zone.querySelector(".dt-upload-text strong");
      const restingText = title.textContent;
      let depth = 0;

      // A field that is full does not invite another file.
      const hasFiles = (event) => {
        return event.dataTransfer && Array.from(event.dataTransfer.types || []).includes("Files") &&
          !zone.closest(".dt-documents-full");
      };

      const rest = () => {
        depth = 0;
        zone.classList.remove("dt-dragover");
        title.textContent = restingText;
      };

      zone.addEventListener("dragenter", (event) => {
        if (!hasFiles(event)) {
          return;
        }

        event.preventDefault();
        depth += 1;
        zone.classList.add("dt-dragover");
        title.textContent = this.texts.drop_here;
      });

      zone.addEventListener("dragover", (event) => {
        if (hasFiles(event)) {
          event.preventDefault();
        }
      });

      zone.addEventListener("dragleave", () => {
        depth -= 1;

        if (depth <= 0) {
          rest();
        }
      });

      zone.addEventListener("drop", (event) => {
        if (!hasFiles(event)) {
          return;
        }

        event.preventDefault();
        event.stopPropagation();
        rest();

        if (event.dataTransfer.files.length) {
          onDrop(event.dataTransfer.files);
        }
      });
    },

    // --- Checklist -------------------------------------------------------

    bindChecklist: function() {
      this.root.addEventListener("click", (event) => {
        const link = event.target.closest(".js-sheet-item a, .js-sheet-chips a");

        if (link) {
          event.preventDefault();
          this.focusField(link.closest("[data-sheet-item]").dataset.sheetItem);
        }
      });
    },

    // --- Side column -----------------------------------------------------

    // Preview and checklist stay in view while the sheet scrolls. The
    // stylesheet needs the height of the block to keep the checklist visible
    // in a low window.
    bindSide: function() {
      const side = this.root.querySelector(".js-sheet-side");

      if (this.sideObserver) {
        this.sideObserver.disconnect();
        this.sideObserver = null;
      }

      if (!side || !window.ResizeObserver) {
        return;
      }

      this.sideObserver = new ResizeObserver(() => {
        side.style.setProperty("--dt-side-height", side.offsetHeight + "px");
      });
      this.sideObserver.observe(side);
    },

    filled: function(name) {
      switch (name) {
      case "title":
        return this.titleValue().length >= Math.max(this.texts.title_min_length, 1);
      case "description":
        return this.descriptionText() !== "";
      case "map":
        return this.placeSet();
      default:
        return this.checkedIn(name);
      }
    },

    refresh: function() {
      this.refreshChecklist();
      this.refreshPreview();
    },

    refreshChecklist: function() {
      const required = this.texts.required;
      const states = {};

      required.forEach((name) => {
        states[name] = this.errors[name] ? "error" : (this.filled(name) ? "done" : "open");
      });

      const done = required.filter((name) => states[name] === "done").length;
      const failed = required.filter((name) => states[name] === "error").length;
      const complete = done === required.length;
      const countText = this.fill(this.texts.count, { done: done, total: required.length });

      this.root.querySelectorAll(".js-sheet-item").forEach((item) => {
        const state = states[item.dataset.sheetItem];

        item.classList.toggle("dt-done", state === "done");
        item.classList.toggle("dt-open", state === "open");
        item.classList.toggle("dt-error", state === "error");
        item.querySelector(".js-sheet-item-state").textContent = this.texts[state + "_state"];
      });

      this.root.querySelectorAll(".js-sheet-count").forEach((count) => {
        count.textContent = countText;
      });

      this.root.querySelectorAll(".js-sheet-progress").forEach((progress) => {
        progress.setAttribute("aria-valuenow", done);
        progress.setAttribute("aria-label", this.fill(this.texts.progress_label, { done: done, total: required.length }));
        progress.firstElementChild.style.width = (required.length ? Math.round(done / required.length * 100) : 0) + "%";
      });

      this.root.querySelectorAll(".js-sheet-checklist, .js-sheet-checklist-short").forEach((list) => {
        list.classList.toggle("dt-complete", complete);
        list.classList.toggle("dt-has-errors", failed > 0);
      });

      this.setText(".js-sheet-note", this.noteText(complete, failed));
      this.refreshShortChecklist(states, complete, failed);
    },

    noteText: function(complete, failed) {
      if (failed === 1) {
        return this.texts.note_errors_one;
      }

      if (failed > 1) {
        return this.fill(this.texts.note_errors_other, { count: failed });
      }

      return complete ? this.texts.note_complete : this.texts.note_open;
    },

    // The phone has no room for the list: it names what is still open as chips
    // right above the button.
    refreshShortChecklist: function(states, complete, failed) {
      const short = this.root.querySelector(".js-sheet-checklist-short");

      if (!short) {
        return;
      }

      const heading = failed > 0 ? this.texts.short_errors : (complete ? this.texts.note_complete : this.texts.short_open);
      const chips = short.querySelector(".js-sheet-chips");
      const wanted = this.texts.required.filter((name) => states[name] !== "done");
      const current = Array.from(chips.children).map((chip) => chip.dataset.sheetItem + ":" + chip.className);

      this.setText(".js-sheet-short-title", heading);
      short.setAttribute("aria-label", heading);

      if (current.join("|") === wanted.map((name) => name + ":" + this.chipClass(states[name])).join("|")) {
        return;
      }

      chips.innerHTML = "";

      wanted.forEach((name) => {
        const chip = document.createElement("li");
        const link = document.createElement("a");

        chip.dataset.sheetItem = name;
        chip.className = this.chipClass(states[name]);
        link.className = "dt-checklist-chip";
        link.href = "#sheet_field_" + name;
        link.textContent = this.texts.items[name];
        chip.appendChild(link);
        chips.appendChild(chip);
      });
    },

    chipClass: function(state) {
      return state === "error" ? "dt-error" : "dt-open";
    },

    // --- Preview ---------------------------------------------------------

    refreshPreview: function() {
      const preview = this.root.querySelector(".js-sheet-preview");

      if (!preview) {
        return;
      }

      this.previewText(preview.querySelector(".js-sheet-preview-title"), this.titleValue(), [72]);
      this.previewText(preview.querySelector(".js-sheet-preview-description"), this.shortDescription(), [100, 94, 58]);
      this.previewSentiment(preview);
      this.previewLabels(preview);
      this.previewCategory(preview);
      this.previewImage(preview);
    },

    // The card of an idea or a report names its category above the title.
    previewCategory: function(preview) {
      const line = preview.querySelector(".js-sheet-preview-category");

      if (!line) {
        return;
      }

      const label = this.chosenCategory();

      line.textContent = label ? label.textContent.trim() : "";
    },

    chosenCategory: function() {
      const input = this.root.querySelector('[data-sheet-field="category"] input:checked');

      return input ? this.root.querySelector('label[for="' + input.id + '"]') : null;
    },

    previewText: function(element, text, barWidths) {
      const empty = text === "";

      if (element.dataset.sheetShown === text) {
        return;
      }

      element.dataset.sheetShown = text;
      element.classList.toggle("dt-preview-empty", empty);
      element.textContent = text;

      if (empty) {
        barWidths.forEach((width) => {
          const bar = document.createElement("span");

          bar.className = "dt-preview-bar";
          bar.style.width = width + "%";
          element.appendChild(bar);
        });
      }
    },

    shortDescription: function() {
      const text = this.descriptionText();

      if (text.length <= this.PREVIEW_LENGTH) {
        return text;
      }

      const cut = text.slice(0, this.PREVIEW_LENGTH);
      const lastSpace = cut.lastIndexOf(" ");

      return (lastSpace > 0 ? cut.slice(0, lastSpace) : cut) + " …";
    },

    previewSentiment: function(preview) {
      const header = preview.querySelector(".js-sheet-preview-header");
      const pill = preview.querySelector(".js-sheet-preview-sentiment");
      const chosen = this.chosenSentiment();

      header.hidden = !chosen;

      if (chosen) {
        pill.textContent = chosen.textContent.trim();
        pill.style.setProperty("--dt-sentiment", chosen.dataset.sentimentColor);
      }
    },

    chosenLabels: function() {
      return Array.from(this.root.querySelectorAll(".js-projekt-label")).filter((label) => {
        const input = document.getElementById(label.htmlFor);

        return input && input.checked;
      });
    },

    // The tile names the first two topics in its text and counts the rest, the
    // way the saved card does (Shared::ProjektLabelsComponent::COMPACT_LIMIT).
    previewLabels: function(preview) {
      const holder = preview.querySelector(".js-sheet-preview-labels");

      if (!holder) {
        return;
      }

      const chosen = this.chosenLabels();
      const shown = chosen.map((label) => label.id).join("|");

      if (holder.dataset.sheetShown === shown) {
        return;
      }

      const list = holder.querySelector(".resource-topics");
      const named = 2;

      holder.dataset.sheetShown = shown;
      holder.hidden = chosen.length === 0;
      list.textContent = "";

      chosen.slice(0, named).forEach((label) => {
        const chip = document.createElement("span");
        const name = document.createElement("span");

        chip.className = "resource-topic";

        if (label.dataset.featureIconName) {
          const icon = document.createElement("i");

          icon.className = "fas fa-" + label.dataset.featureIconName;
          chip.appendChild(icon);
        }

        name.className = "resource-topic--name";
        name.textContent = label.textContent.trim();
        chip.appendChild(name);
        list.appendChild(chip);
      });

      if (chosen.length > named) {
        const more = document.createElement("span");

        more.className = "resource-topic -more";
        more.textContent = "+" + (chosen.length - named);
        list.appendChild(more);
      }
    },

    // Photo first, then the map with the place, then the dot grid. The grid is
    // drawn where the placeholder is, so the three take turns in the document
    // instead of being hidden. With photo and place the map waits behind the
    // photo and the map button brings it in, as on the saved card.
    previewImage: function(preview) {
      const frame = preview.querySelector(".js-sheet-preview-image");

      if (!frame || !this.image) {
        return;
      }

      const source = this.imageChosen ? this.image.querySelector(".js-sheet-image-large").src : "";
      const place = this.previewPlace();
      const shown = [source, place ? place.key : ""].join("|");

      if (frame.dataset.sheetShown !== shown) {
        const both = Boolean(source && place);
        const kept = both && frame.classList.contains("-map-shown");
        const toggle = frame.parentElement.querySelector(".js-sheet-preview-map-toggle");

        frame.dataset.sheetShown = shown;
        frame.innerHTML = "";
        frame.classList.toggle("-map", Boolean(place) && !source);
        frame.classList.toggle("-with-map", both);
        frame.classList.toggle("-map-shown", kept);

        if (toggle) {
          toggle.hidden = !both;
          toggle.setAttribute("aria-pressed", kept ? "true" : "false");
        }

        if (source) {
          const image = document.createElement("img");

          image.className = "resource-image--main";
          image.alt = "";
          image.src = source;
          frame.appendChild(image);

          if (place) {
            const layer = document.createElement("div");

            layer.className = "resource-image--map-layer";
            this.drawPlace(layer, place, true);
            frame.appendChild(layer);
          }
        } else if (place) {
          this.drawPlace(frame, place, false);
        } else {
          const placeholder = document.createElement("div");

          placeholder.className = "resource-image--missing-image-placeholder";
          frame.appendChild(placeholder);
        }
      }

      this.previewPin(frame);
    },

    // The marker on the crop follows the choices in the form the way the
    // marker in the map does: colour of the sentiment, symbol of the label,
    // or both from the category of an idea or a report.
    previewPin: function(frame) {
      const pin = frame.querySelector(".resource-image--map-pin");

      if (!pin) {
        return;
      }

      const sentiment = this.chosenSentiment();
      const category = this.chosenCategory();
      const color = (sentiment && sentiment.dataset.featureColor) ||
        (category && category.dataset.featureColor) || "";
      const icons = this.chosenLabels().map((label) => label.dataset.featureIconName || "circle");
      const fallback = (category && category.dataset.featureIconName) || "circle";
      const icon = icons.length === 1 ? icons[0] : (icons.length > 1 ? "tags" : fallback);
      const shown = color + "|" + icon;

      if (pin.dataset.sheetShown !== shown) {
        pin.dataset.sheetShown = shown;
        pin.innerHTML = App.Utils.markerIconHTML(color, icon);
      }
    },

    // --- Place -----------------------------------------------------------

    // The map writes the place into a hidden field without an event, so the
    // preview looks again whenever something in the map has changed.
    bindPlace: function() {
      if (this.placeObserver) {
        this.placeObserver.disconnect();
        this.placeObserver = null;
      }

      clearTimeout(this.placeTimer);
      this.failedPlaceKey = null;
      this.placeInput = this.root.querySelector("[data-features-input-for]");
      this.placeMap = this.placeInput && document.getElementById(this.placeInput.dataset.featuresInputFor);

      if (!this.placeMap) {
        return;
      }

      const later = () => {
        clearTimeout(this.placeTimer);
        this.placeTimer = setTimeout(() => {
          this.revalidate("map");
          this.refresh();
        }, this.MAP_DELAY);
      };

      ["pointerup", "keyup"].forEach((type) => this.placeMap.addEventListener(type, later));

      if (window.MutationObserver) {
        this.placeObserver = new MutationObserver(later);
        this.placeObserver.observe(this.placeMap, { childList: true, subtree: true });
      }

      later();
    },

    // A place counts once something stands on the map, a pin or a drawing. The
    // latitude says nothing: it holds the middle of the map from the start, and
    // the server drops a place without anything drawn (Mappable).
    placeSet: function() {
      return Boolean(this.placeInput && this.placeCenter());
    },

    // What the preview tile shows of the place, or nothing where there is no
    // place or no map to take the picture from.
    previewPlace: function() {
      const center = this.placeMap ? this.placeCenter() : null;
      const picture = center ? this.mapboxPlaceUrl(center) : null;
      const layer = center && !picture ? this.placeLayer() : null;

      if (!picture && !layer) {
        return null;
      }

      const source = picture ? "mapbox" : layer._url;
      const key = ["map", center.longitude.toFixed(6), center.latitude.toFixed(6), source].join(":");

      if (key === this.failedPlaceKey) {
        return null;
      }

      if (picture) {
        return {
          key: key,
          parts: [{ url: picture, left: 0, top: 0, width: this.MAP_WIDTH, height: this.MAP_HEIGHT }]
        };
      }

      try {
        return { key: key, parts: this.placeParts(layer, center) };
      } catch (error) {
        return null;
      }
    },

    // A Mapbox map is drawn from a style, not from tiles: Mapbox hands out one
    // picture of the whole crop, the one the image of the saved card is built
    // from (MapLocations::CardImageService#mapbox_parts). Mapbox counts its
    // zoom in tiles of 512 pixels, one level less shows the same piece.
    mapboxPlaceUrl: function(center) {
      if (!this.placeMap.classList.contains("mapbox")) {
        return null;
      }

      const style = /^mapbox:\/\/styles\/([\w.-]+\/[\w.-]+)$/.exec(this.placeMap.dataset.mapboxStyleId || "");
      const token = this.placeMap.dataset.mapboxPublicToken;

      if (!style || !token) {
        return null;
      }

      const place = [center.longitude, center.latitude].map((value) => Number(value.toFixed(6))).join(",");

      return "https://api.mapbox.com/styles/v1/" + style[1] + "/static/" + place + "," +
        (this.MAP_ZOOM - 1) + ",0,0/" + this.MAP_WIDTH + "x" + this.MAP_HEIGHT +
        "?access_token=" + encodeURIComponent(token) + "&attribution=false";
    },

    // The middle of everything drawn on the map; a single pin is its own middle.
    placeCenter: function() {
      const points = [];
      const collect = (coordinates) => {
        if (!Array.isArray(coordinates)) {
          return;
        }

        if (typeof coordinates[0] === "number") {
          points.push(coordinates);
        } else {
          coordinates.forEach(collect);
        }
      };
      let drawn;

      try {
        drawn = JSON.parse(this.placeInput.value || "{}") || {};
      } catch (error) {
        return null;
      }

      (drawn.type === "Feature" ? [drawn] : drawn.features || []).forEach((feature) => {
        collect(feature.geometry && feature.geometry.coordinates);
      });

      if (points.length === 0) {
        return null;
      }

      const longitudes = points.map((point) => point[0]);
      const latitudes = points.map((point) => point[1]);

      return {
        longitude: (Math.min.apply(null, longitudes) + Math.max.apply(null, longitudes)) / 2,
        latitude: (Math.min.apply(null, latitudes) + Math.max.apply(null, latitudes)) / 2
      };
    },

    // The layer the map opens with: the image of the saved card is built from
    // the same one.
    placeLayer: function() {
      if (!window.L || !this.placeMap.classList.contains("leaflet")) {
        return null;
      }

      const instance = (App.Map.maps || []).find((map) => map.element === this.placeMap);
      const layers = instance && instance.baseLayers;
      const layer = layers && layers[Object.keys(layers)[0]];

      return layer instanceof L.TileLayer ? layer : null;
    },

    // The pictures the crop is made of, each with its place in the crop: the
    // tiles of a regular layer, or one picture of the whole crop from a WMS.
    placeParts: function(layer, center) {
      const size = this.MAP_TILE_SIZE;
      const world = size * Math.pow(2, this.MAP_ZOOM);
      const latitude = Math.max(-85.0511, Math.min(85.0511, center.latitude));
      const sine = Math.sin(latitude * Math.PI / 180);
      const x = (center.longitude + 180) / 360 * world;
      const y = (0.5 - Math.log((1 + sine) / (1 - sine)) / (4 * Math.PI)) * world;
      const left = Math.round(x - this.MAP_WIDTH / 2);
      const top = Math.round(y - this.MAP_HEIGHT / 2);

      if (layer instanceof L.TileLayer.WMS) {
        return [this.wmsPart(layer, left, top, world)];
      }

      const subdomains = layer.options.subdomains || "abc";
      const parts = [];

      for (let column = Math.floor(left / size); column * size < left + this.MAP_WIDTH; column++) {
        for (let row = Math.floor(top / size); row * size < top + this.MAP_HEIGHT; row++) {
          parts.push({
            url: L.Util.template(layer._url, L.extend({
              s: subdomains[Math.abs(column + row) % subdomains.length],
              x: column,
              y: row,
              z: this.MAP_ZOOM,
              r: ""
            }, layer.options)),
            left: column * size - left,
            top: row * size - top,
            width: size,
            height: size
          });
        }
      }

      return parts;
    },

    wmsPart: function(layer, left, top, world) {
      const circumference = 2 * Math.PI * 6378137;
      const mercator = (x, y) => [(x / world - 0.5) * circumference, (0.5 - y / world) * circumference];
      const northWest = mercator(left, top);
      const southEast = mercator(left + this.MAP_WIDTH, top + this.MAP_HEIGHT);
      const params = L.extend({}, layer.wmsParams, {
        width: this.MAP_WIDTH,
        height: this.MAP_HEIGHT,
        bbox: [northWest[0], southEast[1], southEast[0], northWest[1]].join(",")
      });

      params[parseFloat(params.version) >= 1.3 ? "crs" : "srs"] = "EPSG:3857";

      return {
        url: layer._url + L.Util.getParamString(params, layer._url, layer.options.uppercase),
        left: 0,
        top: 0,
        width: this.MAP_WIDTH,
        height: this.MAP_HEIGHT
      };
    },

    // Draws the crop into the image area itself or, with a photo in front,
    // into the layer behind it.
    drawPlace: function(frame, place, layered) {
      const canvas = document.createElement("canvas");
      const context = canvas.getContext("2d");
      const pin = document.createElement("div");

      canvas.className = layered ? "resource-image--map-image" : "resource-image--main";
      canvas.width = this.MAP_WIDTH;
      canvas.height = this.MAP_HEIGHT;
      context.fillStyle = this.MAP_BACKGROUND;
      context.fillRect(0, 0, canvas.width, canvas.height);

      place.parts.forEach((part) => {
        const image = new Image();

        image.onload = () => context.drawImage(image, part.left, part.top, part.width, part.height);
        // A map with holes is no picture of the place: the dot grid takes over.
        image.onerror = () => {
          this.failedPlaceKey = place.key;
          this.refreshPreview();
        };
        image.src = part.url;
      });

      pin.className = "map-marker resource-image--map-pin";
      frame.appendChild(canvas);
      frame.appendChild(pin);
    },

    // --- Errors ----------------------------------------------------------

    // Errors the server rendered with the page count for the checklist too.
    readRenderedErrors: function() {
      this.root.querySelectorAll(".js-sheet-field").forEach((wrapper) => {
        if (wrapper.querySelector(".dt-error-text")) {
          this.errors[wrapper.dataset.sheetField] = true;
        }
      });
    },

    // A draft only needs its title.
    validate: function(draft) {
      const messages = this.texts.errors;
      const found = {};
      const required = draft ? ["title"] : this.texts.required;

      required.forEach((name) => {
        if (this.filled(name)) {
          return;
        }

        if (name === "title") {
          found.title = this.titleValue() === "" ? messages.title_blank : messages.title_too_short;
        } else if (name === "terms") {
          found.terms = messages.terms_accepted;
        } else {
          found[name] = messages[name + "_blank"];
        }
      });

      // A link that was typed but not added is checked here at the latest.
      if (this.videoInput && this.videoInput.value.trim() !== "" && !this.videoProvider(this.videoInput.value.trim())) {
        found.video = messages.video_invalid;
      }

      return found;
    },

    // A message goes away as soon as its field is in order again.
    revalidate: function(name) {
      if (this.errors[name] && this.filled(name)) {
        this.clearError(name);
      }
    },

    showErrors: function(found) {
      Object.keys(this.errors).forEach((name) => this.clearError(name));
      this.clearGeneralError();

      Object.keys(found).forEach((name) => {
        if (name === "general") {
          this.showGeneralError(found.general);
        } else {
          this.setError(name, found[name]);
        }
      });

      this.refresh();
      this.leadToErrors(found);
    },

    // Called by the similarity check when the server turned the contribution down.
    showServerErrors: function(fieldErrors) {
      this.showErrors(fieldErrors || {});
    },

    // The desk jumps to the first field in question; the phone stays at the
    // button, where the chips name what to check.
    leadToErrors: function(found) {
      const first = this.FIELD_ORDER.concat(["image", "documents", "video"]).find((name) => found[name]);
      const short = this.root.querySelector(".js-sheet-checklist-short");

      if (!first) {
        return;
      }

      if (window.matchMedia(this.DESKTOP_QUERY).matches || !short) {
        this.focusField(first);
      } else {
        short.focus({ preventScroll: true });
        short.scrollIntoView({ block: "nearest" });
      }
    },

    errorLine: function(id, message) {
      const line = document.createElement("p");
      const icon = document.createElement("i");
      const text = document.createElement("span");

      line.className = "dt-error-text";
      line.id = id;
      icon.className = "fas fa-exclamation-circle";
      icon.setAttribute("aria-hidden", "true");
      text.textContent = message;
      line.appendChild(icon);
      line.appendChild(text);

      return line;
    },

    errorId: function(name) {
      return { labels: "projekt_labels_error", sentiment: "sentiment_error" }[name] || "sheet_error_" + name;
    },

    // Where the line stands and which element carries the red border.
    errorPlace: function(name) {
      const wrapper = this.field(name);

      if (!wrapper) {
        return null;
      }

      switch (name) {
      case "title":
        return { holder: wrapper, marked: this.title, described: this.title };
      case "description":
        return { holder: wrapper, marked: this.editor ? this.editor.ui.view.element : this.description, described: null };
      case "labels":
      case "sentiment":
      case "category": {
        const group = wrapper.querySelector("[role=group], [role=radiogroup]");

        return { holder: group, marked: group, described: group };
      }
      case "map":
        return { holder: wrapper, marked: this.placeMap || null, described: null };
      case "terms":
        return {
          holder: wrapper,
          marked: wrapper.querySelector("label.checkbox-label"),
          described: wrapper.querySelector("input[type=checkbox]")
        };
      case "image":
        return { holder: wrapper, marked: wrapper.querySelector(".js-sheet-image-drop"), described: null };
      case "video":
        return { holder: wrapper, marked: wrapper.querySelector("input.dt-input"), described: wrapper.querySelector("input.dt-input") };
      default:
        return { holder: wrapper, marked: null, described: null };
      }
    },

    setError: function(name, message) {
      const place = this.errorPlace(name);

      if (!place) {
        this.showGeneralError(message);
        return;
      }

      this.clearError(name);
      this.errors[name] = message;
      place.holder.appendChild(this.errorLine(this.errorId(name), message));
      this.markInvalid(name, true);
    },

    clearError: function(name) {
      const place = this.errorPlace(name);

      if (!this.errors[name] || !place) {
        return;
      }

      delete this.errors[name];
      place.holder.querySelectorAll(".dt-error-text").forEach((line) => line.remove());
      this.markInvalid(name, false);
      this.refreshChecklist();
    },

    markInvalid: function(name, invalid) {
      const place = this.errorPlace(name);
      const id = this.errorId(name);

      if (place.marked) {
        place.marked.classList.toggle("dt-invalid", invalid);
      }

      if (place.described) {
        this.describe(place.described, id, invalid);
      }

      if (name === "description" && this.editor) {
        this.editor.editing.view.change((writer) => {
          const root = this.editor.editing.view.document.getRoot();

          if (invalid) {
            writer.setAttribute("aria-invalid", "true", root);
            writer.setAttribute("aria-describedby", id, root);
          } else {
            writer.removeAttribute("aria-invalid", root);
            writer.removeAttribute("aria-describedby", root);
          }
        });
      }
    },

    describe: function(element, id, invalid) {
      const ids = (element.getAttribute("aria-describedby") || "").split(" ").filter((other) => other && other !== id);

      if (invalid) {
        ids.push(id);
        element.setAttribute("aria-invalid", "true");
      } else {
        element.removeAttribute("aria-invalid");
      }

      if (ids.length) {
        element.setAttribute("aria-describedby", ids.join(" "));
      } else {
        element.removeAttribute("aria-describedby");
      }
    },

    generalErrorHolder: function() {
      return this.root.querySelector(".js-sheet-general-error");
    },

    // One line above the button for everything that belongs to no field, such
    // as a request that never reached the server.
    showGeneralError: function(message) {
      const holder = this.generalErrorHolder();

      if (!holder) {
        return;
      }

      const line = this.errorLine("sheet_error_general", message || this.texts.errors.general);

      line.classList.add("dt-error-general");
      line.setAttribute("role", "alert");
      holder.innerHTML = "";
      holder.appendChild(line);
    },

    clearGeneralError: function() {
      const holder = this.generalErrorHolder();

      if (holder) {
        holder.innerHTML = "";
      }
    },

    focusField: function(name) {
      const wrapper = this.field(name);

      if (!wrapper) {
        return;
      }

      const calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

      wrapper.scrollIntoView({ block: "center", behavior: calm ? "auto" : "smooth" });

      if (name === "description" && this.editor) {
        this.editor.editing.view.focus();
        return;
      }

      const target = wrapper.querySelector("textarea, input:checked, input:not([type=hidden]), button");

      if (target) {
        target.focus({ preventScroll: true });
      }
    },

    // --- Page-wide listeners (bound once, they outlive Turbolinks visits) --

    bindDocument: function() {
      if (this.documentBound) {
        return;
      }

      this.documentBound = true;

      // Runs before the similarity check and before the button gets disabled,
      // so a form with open entries never leaves the page.
      document.addEventListener("submit", (event) => {
        if (!this.controls(event.target) || this.root.dataset.sheetValidate !== "true") {
          return;
        }

        const found = this.validate(Boolean(event.submitter && event.submitter.matches(".js-save-draft")));

        if (Object.keys(found).length === 0) {
          this.clearGeneralError();
          return;
        }

        event.preventDefault();
        event.stopPropagation();
        this.showErrors(found);
      }, true);

      // A file that misses its field must not replace the page. Dragged text
      // and links keep their normal behaviour (editor, text fields).
      ["dragover", "drop"].forEach((type) => {
        document.addEventListener(type, (event) => {
          const types = event.dataTransfer ? Array.from(event.dataTransfer.types || []) : [];

          if (this.root && document.contains(this.root) && types.includes("Files")) {
            event.preventDefault();
          }
        });
      });

      window.addEventListener("scroll", () => this.updateScrolled(), { passive: true });
    },

    // The assistant button shrinks to its icon once the page is scrolled.
    updateScrolled: function() {
      const active = this.root && document.contains(this.root);

      document.body.classList.toggle("dt-scrolled", Boolean(active) && window.scrollY > this.SCROLLED_AFTER);
    },

    // --- Helpers ---------------------------------------------------------

    fill: function(template, values) {
      return Object.keys(values).reduce((text, key) => {
        return text.replace("%{" + key + "}", values[key]);
      }, template);
    },

    setText: function(selector, text) {
      this.root.querySelectorAll(selector).forEach((element) => {
        if (element.textContent.trim() !== text.trim()) {
          element.textContent = text;
        }
      });
    }
  };
}).call(this);
