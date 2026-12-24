(function() {
  "use strict";

  App.Studio.Projekt.AiBuildWithPrompt = {
    initialized: false,

    initialize() {
      if (this.initialized) return;

      const $document = $(document);

      $document.on("click", ".js-projekt-prompt-trigger", this.handlePromptTrigger.bind(this));
      $document.on("click", ".js-projekt-prompt-submit", this.handleSubmit.bind(this));
      $document.on("click", ".js-projekt-prompt-cancel", this.handleCancel.bind(this));
      $document.on("input", ".js-projekt-prompt-input", this.clearError.bind(this));

      this.initialized = true;
    },

    handlePromptTrigger(e) {
      e.preventDefault();

      if (App.Studio.Projekt.isAiTriggerDisabled(e.currentTarget)) return;

      $(".js-projekt-content-start-buttons").hide();
      $(".js-content-start-section--title").hide();
      $(".js-projekt-start-with-prompt-form").show();
      $(".js-projekt-prompt-input").focus();
    },

    handleSubmit(e) {
      e.preventDefault();
      const prompt = $(".js-projekt-prompt-input").val().trim();

      if (!prompt) {
        $(".js-projekt-prompt-error").prop("hidden", false);
        $(".js-projekt-prompt-input").addClass("-error").trigger("focus");
        return;
      }

      this.generateContentFromPrompt(prompt);
    },

    handleCancel(e) {
      e.preventDefault();
      this.resetForm();
    },

    clearError() {
      $(".js-projekt-prompt-error").prop("hidden", true);
      $(".js-projekt-prompt-input").removeClass("-error");
    },

    generateContentFromPrompt(prompt) {
      App.Studio.Projekt.AiFileImport.showLoader("Inhalte werden generiert...");

      const projektId = App.Studio.Projekt.getCurrentProjektId();

      App.Ajax
        .request({
          url: `/${App.routeNamespace}/projekts/${projektId}/projekt_content_blocks/ai_generate_with_prompt`,
          type: "POST",
          dataType: "json",
          data: { prompt }
        })
        .then((data) => {
          if (data.error) {
            this.hideLoader();
            alert(data.error.message || "Fehler beim Generieren der Inhalte");
          } else if (data.status_url) {
            this.startStatusCheck(data.status_url);
          } else {
            this.hideLoader();
            location.reload();
          }
        })
        .catch(() => {
          this.hideLoader();
          alert("Netzwerkfehler beim Generieren der Inhalte");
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
      alert("Timeout beim Generieren der Inhalte. Bitte versuchen Sie es erneut.");
    },

    handleStatusResponse(response, statusUrl) {
      if (!this.statusCheckActive) {
        return;
      }

      if (response.status === "completed") {
        this.statusCheckActive = false;
        window.location.reload();
      } else if (response.status === "failed") {
        this.handleStatusCheckFailure(response);
      } else {
        setTimeout(() => this.poll(statusUrl), 7000);
      }
    },

    handleStatusCheckFailure(response) {
      this.statusCheckActive = false;
      this.hideLoader();
      if (response.error) {
        alert(response.error.message || "Fehler beim Generieren der Inhalte");
      } else {
        alert("Fehler beim Generieren der Inhalte. Bitte versuchen Sie es erneut.");
      }
    },

    handleStatusCheckError(statusUrl) {
      if (this.statusCheckActive) {
        setTimeout(() => this.poll(statusUrl), 7000);
      }
    },

    resetForm() {
      $(".js-projekt-prompt-input").val('');
      this.clearError();
      $(".js-projekt-start-with-prompt-form").hide();
      $(".js-projekt-content-start-buttons").show();
      $(".js-content-start-section--title").show();
    },

    hideLoader() {
      $(".js-projekt-file-import-loader").hide();
      this.resetForm();
    }
  };
}).call(this);
