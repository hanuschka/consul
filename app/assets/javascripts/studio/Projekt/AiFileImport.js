App.Studio.Projekt.AiFileImport = {
  initialized: false,
  maxFileSize: 524288000,
  allowedExtensions: ['pdf', 'docx', 'odt'],
  statusCheckTimeout: 7000,
  statusCheckActive: false,
  selectedFile: null,

  initialize() {
    if (this.initialized) return;

    const $document = $(document);

    $document.on("click", ".js-projekt-file-import-trigger", this.handleButtonClick.bind(this));
    $document.on("change", ".js-projekt-file-import-input", this.handleFileSelect.bind(this));
    $document.on("click", ".js-projekt-file-import-submit", this.handleSubmit.bind(this));
    $document.on("click", ".js-projekt-file-import-cancel", this.handleCancel.bind(this));
    $document.on("click", ".js-projekt-file-import-select-other", this.handleSelectOther.bind(this));
    $document.on("dragenter dragover", ".js-projekt-file-import-drop", this.handleDragOver.bind(this));
    $document.on("dragleave", ".js-projekt-file-import-drop", this.handleDragLeave.bind(this));
    $document.on("drop", ".js-projekt-file-import-drop", this.handleDrop.bind(this));
    $document.on("click", ".js-projekt-prompt-suggestion", this.handleSuggestion.bind(this));
    $document.on("turbolinks:before-visit", () => { this.stopStatusCheck(); });

    this.initialized = true;
  },

  handleButtonClick(e) {
    e.preventDefault();

    if (App.Studio.Projekt.isAiTriggerDisabled(e.currentTarget)) return;

    this.showFileImportForm();
  },

  showFileImportForm() {
    $(".js-projekt-content-start-buttons").hide();
    $(".js-content-start-section--title").hide();
    $(".js-projekt-file-import-preview").removeClass("-has-file").show();
    this.clearError();
    $(".js-projekt-file-import-drop").trigger("focus");
  },

  handleFileSelect(e) {
    const file = e.target.files[0];
    if (!file) return;

    this.chooseFile(file);
  },

  // A file dragged onto the drop area goes the same way as one from the dialog.
  handleDragOver(e) {
    e.preventDefault();
    $(e.currentTarget).addClass("-dragging");
  },

  handleDragLeave(e) {
    $(e.currentTarget).removeClass("-dragging");
  },

  handleDrop(e) {
    e.preventDefault();
    $(e.currentTarget).removeClass("-dragging");

    const files = e.originalEvent.dataTransfer && e.originalEvent.dataTransfer.files;
    if (files && files[0]) this.chooseFile(files[0]);
  },

  chooseFile(file) {
    const validation = this.validateFile(file);
    if (!validation.valid) {
      $(".js-projekt-file-import-input").val('');
      this.showError(validation.error);
      return;
    }

    this.selectedFile = file;
    this.clearError();
    this.showFilePreview(file);
  },

  // A suggestion writes its sentence into its field, below what is already there.
  handleSuggestion(e) {
    e.preventDefault();

    const $button = $(e.currentTarget);
    const $field = $($button.data("target"));
    const sentence = String($button.data("text"));
    const current = $field.val().trim();

    if (!current.includes(sentence)) {
      $field.val(current ? `${current}\n${sentence}` : sentence);
    }
    $field.trigger("focus");
  },

  showError(message) {
    $(".js-projekt-file-import-error-text").text(message);
    $(".js-projekt-file-import-error").prop("hidden", false);

    if (!this.selectedFile) {
      $(".js-projekt-file-import-drop").addClass("-error").trigger("focus");
    }
  },

  clearError() {
    $(".js-projekt-file-import-error").prop("hidden", true);
    $(".js-projekt-file-import-error-text").text("");
    $(".js-projekt-file-import-drop").removeClass("-error");
  },

  formatFileSize(bytes) {
    const megabytes = Math.max(bytes / 1048576, 0.1);
    const locale = document.documentElement.lang || "de";

    return `${megabytes.toLocaleString(locale, { maximumFractionDigits: 1 })} MB`;
  },

  showFilePreview(file) {
    const extension = file.name.split('.').pop().toLowerCase();
    const iconClass = this.getFileIconClass(extension);
    const displayName = this.truncateFilename(file.name, 80);

    $(".js-projekt-file-import-filename").text(displayName);
    $(".js-projekt-file-import-icon").removeClass().addClass(`fas ${iconClass} js-projekt-file-import-icon`);
    $(".js-projekt-file-import-size").text(this.formatFileSize(file.size));
    $(".js-projekt-content-start-buttons").hide();
    $(".js-content-start-section--title").hide();
    $(".js-projekt-file-import-preview").addClass("-has-file").show();
    $(".js-projekt-file-import-user-prompt").focus();
  },

  getFileIconClass(extension) {
    const iconMap = {
      pdf: 'fa-file-pdf',
      docx: 'fa-file-word',
      odt: 'fa-file-alt'
    };
    return iconMap[extension] || 'fa-file';
  },

  truncateFilename(filename, maxLength) {
    if (filename.length <= maxLength) {
      return filename;
    }

    const extension = filename.split('.').pop();
    const nameWithoutExt = filename.slice(0, -(extension.length + 1));
    const availableLength = maxLength - extension.length - 4;
    const halfLength = Math.floor(availableLength / 2);

    const start = nameWithoutExt.slice(0, halfLength);
    const end = nameWithoutExt.slice(-halfLength);

    return `${start}...${end}.${extension}`;
  },

  handleSubmit(e) {
    e.preventDefault();

    if (!this.selectedFile) {
      this.showError($(".js-projekt-file-import-error").data("missing-file"));
      return;
    }

    const userPrompt = $(".js-projekt-file-import-user-prompt").val().trim();
    this.uploadFile(this.selectedFile, userPrompt);
  },

  handleCancel(e) {
    e.preventDefault();
    this.resetFileSelection();
  },

  handleSelectOther(e) {
    e.preventDefault();
    $(".js-projekt-file-import-input").val('');
    $(".js-projekt-file-import-input").click();
  },

  resetFileSelection() {
    this.selectedFile = null;
    $(".js-projekt-file-import-input").val('');
    $(".js-projekt-file-import-user-prompt").val('');
    this.clearError();
    $(".js-projekt-file-import-preview").removeClass("-has-file").hide();
    $(".js-projekt-content-start-buttons").show();
    $(".js-content-start-section--title").show();
  },

  validateFile(file) {
    const extension = file.name.split('.').pop().toLowerCase();

    if (!this.allowedExtensions.includes(extension)) {
      return {
        valid: false,
        error: "Ungültiges Dateiformat. Bitte laden Sie eine PDF, DOCX oder ODT Datei hoch."
      };
    }

    if (file.size > this.maxFileSize) {
      return {
        valid: false,
        error: "Datei ist zu groß (max. 500MB)"
      };
    }

    return { valid: true };
  },

  uploadFile(file, userPrompt) {
    this.showLoader();

    const projektId = App.Studio.Projekt.getCurrentProjektId();
    const formData = new FormData();
    formData.append('file', file);
    if (userPrompt) {
      formData.append('user_prompt', userPrompt);
    }

    App.Ajax
      .request({
        url: `/${App.routeNamespace}/projekts/${projektId}/projekt_content_blocks/ai_generate_with_file`,
        type: "POST",
        dataType: "json",
        contentType: false,
        processData: false,
        data: formData
      })
      .then((data) => {
        if (data.error) {
          this.hideLoader();
          this.handleError(data.error);
        } else if (data.status_url) {
          this.startStatusCheck(data.status_url);
        } else {
          this.hideLoader();
          location.reload();
        }
      })
      .catch(() => {
        this.hideLoader();
        alert("Netzwerkfehler beim Upload");
      });
  },

  startStatusCheck(statusUrl) {
    this.statusCheckActive = true;
    this.statusCheckAttempts = 0;
    this.poll(statusUrl);
  },

  poll(statusUrl) {
    if (!this.statusCheckActive) {
      return;
    }

    if (this.statusCheckAttempts >= 300) {
      this.handleStatusCheckTimeout();
      return;
    }

    this.statusCheckAttempts++;

    App.Ajax
      .request({
        url: statusUrl,
        method: "GET",
        dataType: "json"
      })
      .then((response) => this.handleStatusResponse(response, statusUrl))
      .catch(() => this.handleStatusCheckError(statusUrl));
  },

  handleStatusCheckTimeout() {
    this.statusCheckActive = false;
    this.hideLoader();
    alert("Timeout beim Importieren des Dokuments. Bitte versuchen Sie es erneut.");
  },

  handleStatusResponse(response, statusUrl) {
    if (!this.statusCheckActive) {
      return;
    }

    if (response.status === "completed") {
      this.statusCheckActive = false;
      window.location.reload()
    } else if (response.status === "failed") {
      this.handleStatusCheckFailure(response);
    } else {
      setTimeout(() => this.poll(statusUrl), this.statusCheckTimeout);
    }
  },

  handleStatusCheckFailure(response) {
    this.statusCheckActive = false;
    this.hideLoader();
    if (response.error) {
      this.handleError(response.error);
    } else {
      alert("Fehler beim Importieren des Dokuments. Bitte versuchen Sie es erneut.");
    }
  },

  handleStatusCheckError(statusUrl) {
    if (this.statusCheckActive) {
      setTimeout(() => this.poll(statusUrl), this.statusCheckTimeout);
    }
  },

  stopStatusCheck() {
    this.statusCheckActive = false;
  },

  handleError(error) {
    alert(error.message);
  },

  showLoader(message = "Dokument wird verarbeitet...") {
    $(".js-projekt-file-import-preview").hide();
    $(".js-projekt-start-with-prompt-form").hide();
    $(".js-projekt-content-start-buttons").hide();
    $(".js-content-start-section--title").hide();
    $(".js-projekt-loader-message").text(message);
    $(".js-projekt-file-import-loader").show();
  },

  hideLoader() {
    $(".js-projekt-file-import-loader").hide();
    $(".js-projekt-file-import-preview").show();
    this.resetFileSelection();
  },

};
