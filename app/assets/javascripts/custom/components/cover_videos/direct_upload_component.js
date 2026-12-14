(function() {
  "use strict";
  App.CoverVideoDirectUploadComponent = {
    initialize: function() {
      $(".js-cover-video-upload").each(function(_, component) {
        App.CoverVideoDirectUploadComponent.initForOneComponent(component);
      });
    },

    initForOneComponent: function(component) {
      if (component.dataset.initialized === "true") {
        return;
      }
      component.dataset.initialized = "true";

      var input = component.querySelector(".js-cover-video-upload--input");

      // The upload plugin swaps the file input for a fresh copy after every
      // upload, so the picker asks for the current one on each click.
      var openPicker = function() {
        component.querySelector(".js-cover-video-upload--input").click();
      };

      component.querySelector(".js-cover-video-upload--select").addEventListener("click", openPicker);
      component.querySelector(".js-cover-video-upload--replace").addEventListener("click", openPicker);

      component.querySelector(".js-cover-video-upload--remove").addEventListener("click", function(e) {
        e.preventDefault();
        App.CoverVideoDirectUploadComponent.removeFile(component);
      });

      App.CoverVideoDirectUploadComponent.initDropZone(component);

      $(input).fileupload({
        paramName: "attachment",
        formData: null,
        dropZone: $(component),
        pasteZone: null,
        add: function(_e, data) {
          var file = data.files[0];
          var error = App.CoverVideoDirectUploadComponent.validationError(component, file);

          App.CoverVideoDirectUploadComponent.clearErrors(component);

          if (error) {
            App.CoverVideoDirectUploadComponent.showError(component, error);
            return;
          }

          component.pendingFile = file;
          App.CoverVideoDirectUploadComponent.setProgress(component, 0);
          data.submit();
        },

        progress: function(_e, data) {
          var progress = parseInt(data.loaded / data.total * 100, 10);
          App.CoverVideoDirectUploadComponent.setProgress(component, progress);
        },

        done: function(_e, data) {
          App.CoverVideoDirectUploadComponent.clearProgress(component);
          App.CoverVideoDirectUploadComponent.setFile(
            component, data.result.cached_attachment, data.result.filename, component.pendingFile
          );
        },

        fail: function(_e, data) {
          var response = data.jqXHR && data.jqXHR.responseJSON;
          var message = (response && response.errors) || component.dataset.uploadError;

          App.CoverVideoDirectUploadComponent.clearProgress(component);
          App.CoverVideoDirectUploadComponent.showError(component, message);
        }
      });
    },

    // The empty field invites a dropped file the way the image field does.
    initDropZone: function(component) {
      var zone = component.querySelector(".js-cover-video-upload--drop");
      var title = component.querySelector(".js-cover-video-upload--title");
      var depth = 0;

      zone.restingText = title.textContent;

      var hasFiles = function(event) {
        return event.dataTransfer && Array.prototype.indexOf.call(event.dataTransfer.types || [], "Files") !== -1;
      };

      var rest = function() {
        depth = 0;
        zone.classList.remove("dt-dragover");
        title.textContent = zone.restingText;
      };

      zone.addEventListener("dragenter", function(event) {
        if (!hasFiles(event)) {
          return;
        }

        depth += 1;
        zone.classList.add("dt-dragover");
        title.textContent = component.dataset.dropText;
      });

      zone.addEventListener("dragleave", function() {
        depth -= 1;

        if (depth <= 0) {
          rest();
        }
      });

      zone.addEventListener("drop", rest);
    },

    validationError: function(component, file) {
      var acceptedTypes = component.dataset.acceptedTypes.split(",");
      var acceptedExtensions = component.dataset.acceptedExtensions.split(",");
      var extension = (file.name || "").split(".").pop().toLowerCase();
      var validType = acceptedTypes.indexOf(file.type) !== -1 || acceptedExtensions.indexOf(extension) !== -1;

      if (!validType) {
        return component.dataset.typeError;
      }

      if (file.size > parseInt(component.dataset.maxFileSize, 10)) {
        return component.dataset.sizeError;
      }

      return null;
    },

    setFile: function(component, cachedAttachment, fileName, file) {
      var fileNameElement = component.querySelector(".js-cover-video-upload--file-name");
      var note = component.querySelector(".js-cover-video-upload--note");

      component.querySelector(".js-cover-video-upload--cached-attachment").value = cachedAttachment;
      component.querySelector(".js-cover-video-upload--destroy").value = "0";
      fileNameElement.textContent = fileName;
      fileNameElement.title = fileName;
      note.textContent = file ? App.CoverVideoDirectUploadComponent.humanSize(file.size) : "";

      App.CoverVideoDirectUploadComponent.showPreview(component, file);
      component.classList.add("-file-set");
      App.CoverVideoDirectUploadComponent.announce(
        component, component.dataset.uploadedText.replace("%{name}", fileName)
      );
      component.querySelector(".js-cover-video-upload--replace").focus();
    },

    // The card shows the first frame of the chosen file. A format the browser
    // cannot play keeps the dark frame with the play mark.
    showPreview: function(component, file) {
      var video = component.querySelector(".js-cover-video-upload--preview");

      App.CoverVideoDirectUploadComponent.clearPreview(component);
      App.CoverVideoDirectUploadComponent.removeStill(component);

      if (!file || !window.URL || !URL.createObjectURL) {
        return;
      }

      video.onloadeddata = function() {
        video.hidden = false;
      };
      video.onerror = function() {
        video.hidden = true;
      };
      component.previewUrl = URL.createObjectURL(file);
      video.src = component.previewUrl + "#t=0.1";
    },

    clearPreview: function(component) {
      var video = component.querySelector(".js-cover-video-upload--preview");

      video.hidden = true;

      if (video.getAttribute("src")) {
        video.removeAttribute("src");
        video.load();
      }

      if (component.previewUrl) {
        URL.revokeObjectURL(component.previewUrl);
        component.previewUrl = null;
      }
    },

    removeStill: function(component) {
      var still = component.querySelector(".js-cover-video-upload--still");

      if (still) {
        still.parentNode.removeChild(still);
      }
    },

    removeFile: function(component) {
      var fileNameElement = component.querySelector(".js-cover-video-upload--file-name");

      component.querySelector(".js-cover-video-upload--cached-attachment").value = "";

      if (component.querySelector(".js-cover-video-upload--id").value !== "") {
        component.querySelector(".js-cover-video-upload--destroy").value = "1";
      }

      fileNameElement.textContent = "";
      fileNameElement.title = "";
      component.querySelector(".js-cover-video-upload--note").textContent = "";
      App.CoverVideoDirectUploadComponent.clearPreview(component);
      App.CoverVideoDirectUploadComponent.removeStill(component);

      component.classList.remove("-file-set");
      App.CoverVideoDirectUploadComponent.clearErrors(component);
      App.CoverVideoDirectUploadComponent.announce(component, component.dataset.removedText);
      component.querySelector(".js-cover-video-upload--select").focus();
    },

    setProgress: function(component, progress) {
      var text = component.dataset.uploadingText.replace("%{percent}", progress);

      component.classList.add("-uploading");
      component.querySelector(".js-cover-video-upload--progress-bar").style.width = progress + "%";
      component.querySelector(".js-cover-video-upload--title").textContent = text;

      // Screen readers hear the start and every quarter, not every percent.
      if (progress % 25 === 0) {
        App.CoverVideoDirectUploadComponent.announce(component, text);
      }
    },

    clearProgress: function(component) {
      var zone = component.querySelector(".js-cover-video-upload--drop");

      component.classList.remove("-uploading");
      component.querySelector(".js-cover-video-upload--progress-bar").style.width = "0";
      component.querySelector(".js-cover-video-upload--title").textContent = zone.restingText;
    },

    announce: function(component, text) {
      component.querySelector(".js-cover-video-upload--status").textContent = text;
    },

    humanSize: function(bytes) {
      var megabytes = bytes / (1024 * 1024);
      var locale = document.documentElement.lang || "de";

      if (megabytes >= 1) {
        return megabytes.toLocaleString(locale, { maximumFractionDigits: 1 }) + " MB";
      }

      return Math.max(1, Math.round(bytes / 1024)).toLocaleString(locale) + " KB";
    },

    showError: function(component, message) {
      var error = document.createElement("p");
      var icon = document.createElement("i");
      var text = document.createElement("span");

      error.className = "dt-error-text";
      error.setAttribute("role", "alert");
      icon.className = "fas fa-exclamation-circle";
      icon.setAttribute("aria-hidden", "true");
      text.textContent = message;
      error.appendChild(icon);
      error.appendChild(text);
      component.querySelector(".js-cover-video-upload--errors").appendChild(error);
    },

    clearErrors: function(component) {
      component.querySelector(".js-cover-video-upload--errors").innerHTML = "";
    }
  };
}).call(this);
