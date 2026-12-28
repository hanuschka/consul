(function() {
  "use strict";

  App.AiProposalFlow = {
    initialize() {
      this.initCharCounter();
      this.initStep1SubmitLoader();
      this.initStep2ImageGeneration();
      this.initStep2SubmitLoader();
      this.initStep2RemoveImage();
      this.initWaitForms();
    },

    // A button that starts the evaluation again: the wait is shown like on the step before.
    initWaitForms() {
      $(".js-ai-flow-wait-form").on("submit", () => this.showLoader());

      // A step the browser brings back from its memory ("back") must not still wait.
      $(window).off("pageshow.aiFlow").on("pageshow.aiFlow", (event) => {
        if (event.originalEvent && event.originalEvent.persisted) this.hideLoader();
      });
    },

    initCharCounter() {
      const $textarea = $(".js-ai-flow-idea-textarea");
      const $counter = $(".js-ai-flow-char-count");

      if (!$textarea.length) return;

      $counter.text($textarea.val().length);

      $textarea.on("input", function() { $counter.text(this.value.length); });
    },

    initStep1SubmitLoader() {
      const $form = $(".js-ai-flow-step1-form");

      if (!$form.length) return;

      $form.on("submit", (e) => {
        const value = $(".js-ai-flow-idea-textarea").val().trim();

        if (!value) {
          e.preventDefault();
          return;
        }

        this.showLoader();
      });
    },

    initStep2ImageGeneration() {
      const $body = $(".js-ai-flow-step2-body");

      if (!$body.length) return;

      const dataset = $body.get(0).dataset;

      if (!dataset.imagePrompt) return;
      if (dataset.hasImage === "true") return;

      this.generateAndAssignImage(dataset);
    },

    IMAGE_GENERATION_MAX_WAIT_MS: 25000,

    generateAndAssignImage(dataset) {
      App.DirectUploadComponent.toggleGeneratingPlaceholderAnimation(true);
      this.setSubmitButtonDisabled(true);

      const safetyTimer = setTimeout(() => {
        this.setSubmitButtonDisabled(false);
      }, this.IMAGE_GENERATION_MAX_WAIT_MS);

      setTimeout(() => {
        App.Ajax
          .post(dataset.generateImageUrl, {
            prompt: dataset.imagePrompt,
            aspect_ratio: dataset.aspectRatio,
            codename: dataset.codename,
            consul_projekt_phase_id: dataset.projektPhaseId,
            resource_type: dataset.resourceType,
            resource_id: dataset.resourceId
          })
          .then(
            (responseData) => {
              clearTimeout(safetyTimer);

              const $upload = $(".js-direct-image-upload:visible").first();

              $upload.find(".js-direct-image-upload-image-preview").attr("src", responseData.image_url);
              $upload.find(".js-direct-image-upload--preview-area").addClass("-preview-set");

              App.DirectUploadComponent.toggleGeneratingPlaceholderAnimation(false);
              this.setSubmitButtonDisabled(false);
            },
            (request) => {
              clearTimeout(safetyTimer);
              App.DirectUploadComponent.toggleGeneratingPlaceholderAnimation(false);
              this.setSubmitButtonDisabled(false);
              this.showImageError(request.responseJSON && request.responseJSON.error);
            }
          );
      }, 100);
    },

    // The generated image is optional to the draft, so a failure is reported in
    // place of the picture rather than blocking the form.
    showImageError(message) {
      if (!message) return;

      const $upload = $(".js-direct-image-upload:visible").first();

      if ($upload.length === 0) return;

      let $error = $upload.find(".js-ai-image-error");

      if ($error.length === 0) {
        $error = $("<div class='callout alert js-ai-image-error'></div>");
        $upload.prepend($error);
      }

      $error.text(message);
    },

    setSubmitButtonDisabled(disabled) {
      $(".js-ai-flow-step2-submit").prop("disabled", disabled);
    },

    initStep2RemoveImage() {
      const $body = $(".js-ai-flow-step2-body");

      if (!$body.length) return;

      const dataset = $body.get(0).dataset;

      if (!dataset.removeImageUrl) return;

      $body.on("click", ".action-remove a.delete", () => {
        App.Ajax.delete(dataset.removeImageUrl, {
          resource_type: dataset.resourceType,
          resource_id: dataset.resourceId
        });

        $body.find(".js-direct-image-upload--id").val("");
        $body.find(".js-direct-image-upload--cached-attachment").val("");
      });
    },

    initStep2SubmitLoader() {
      const $form = $(".js-ai-flow-step2-form");

      if (!$form.length) return;

      $form.on("submit", () => this.showLoader());
    },

    showLoader() {
      const $body = $(".js-ai-flow-body");

      $body.addClass("-loading");
      // The wait lies above the step: nothing below it is reached with the keyboard
      // meanwhile, so the step is not sent a second time.
      $body.children().not(".js-ai-proposal-loader").attr("inert", "");
      $(".js-ai-proposal-loader").removeAttr("hidden");
      this.scrollStepToMiddle($body.get(0));
    },

    // The similar-contributions check submits step 2 by hand, so the step can
    // come back to the citizen without a page load and the loader has to be
    // taken down again.
    hideLoader() {
      $(".js-ai-flow-body").removeClass("-loading").children().removeAttr("inert");
      $(".js-ai-proposal-loader").attr("hidden", "hidden");
    },

    scrollStepToMiddle(stepElement) {
      if (!stepElement) return;

      stepElement.scrollIntoView({ behavior: "smooth", block: "center" });
    }
  };
}).call(this);
