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

      component.querySelector(".js-cover-video-upload--select").addEventListener("click", function() {
        component.querySelector(".js-cover-video-upload--input").click();
      });

      component.querySelector(".js-cover-video-upload--remove").addEventListener("click", function(e) {
        e.preventDefault();
        App.CoverVideoDirectUploadComponent.removeFile(component);
      });

      $(component.querySelector(".js-cover-video-upload--input")).fileupload({
        paramName: "attachment",
        formData: null,
        dropZone: $(component),
        pasteZone: null,
        add: function(_e, data) {
          var error = App.CoverVideoDirectUploadComponent.validationError(component, data.files[0]);

          App.CoverVideoDirectUploadComponent.clearErrors(component);

          if (error) {
            App.CoverVideoDirectUploadComponent.showError(component, error);
            return;
          }

          App.CoverVideoDirectUploadComponent.setProgress(component, 0);
          data.submit();
        },

        progress: function(_e, data) {
          var progress = parseInt(data.loaded / data.total * 100, 10);
          App.CoverVideoDirectUploadComponent.setProgress(component, progress);
        },

        done: function(_e, data) {
          App.CoverVideoDirectUploadComponent.clearProgress(component);
          App.CoverVideoDirectUploadComponent.setFile(component, data.result.cached_attachment, data.result.filename);
        },

        fail: function(_e, data) {
          var response = data.jqXHR && data.jqXHR.responseJSON;
          var message = (response && response.errors) || component.dataset.uploadError;

          App.CoverVideoDirectUploadComponent.clearProgress(component);
          App.CoverVideoDirectUploadComponent.showError(component, message);
        }
      });
    },

    validationError: function(component, file) {
      var acceptedTypes = component.dataset.acceptedTypes.split(",");
      var acceptedExtensions = component.dataset.acceptedExtensions.split(",");
      var extension = (file.name || "").split(".").pop().toLowerCase();
      var validType = file.type ? acceptedTypes.indexOf(file.type) !== -1 : acceptedExtensions.indexOf(extension) !== -1;

      if (!validType) {
        return component.dataset.typeError;
      }

      if (file.size > parseInt(component.dataset.maxFileSize, 10)) {
        return component.dataset.sizeError;
      }

      return null;
    },

    setFile: function(component, cachedAttachment, fileName) {
      var fileNameElement = component.querySelector(".js-cover-video-upload--file-name");

      component.querySelector(".js-cover-video-upload--cached-attachment").value = cachedAttachment;
      component.querySelector(".js-cover-video-upload--destroy").value = "0";
      fileNameElement.textContent = fileName;
      fileNameElement.title = fileName;
      component.classList.add("-file-set");
    },

    removeFile: function(component) {
      var fileNameElement = component.querySelector(".js-cover-video-upload--file-name");

      component.querySelector(".js-cover-video-upload--cached-attachment").value = "";

      if (component.querySelector(".js-cover-video-upload--id").value !== "") {
        component.querySelector(".js-cover-video-upload--destroy").value = "1";
      }

      fileNameElement.textContent = "";
      fileNameElement.title = "";
      component.classList.remove("-file-set");
      App.CoverVideoDirectUploadComponent.clearErrors(component);
      component.querySelector(".js-cover-video-upload--select").focus();
    },

    setProgress: function(component, progress) {
      component.classList.add("-uploading");
      component.querySelector(".js-cover-video-upload--progress-bar").style.width = progress + "%";
    },

    clearProgress: function(component) {
      component.classList.remove("-uploading");
      component.querySelector(".js-cover-video-upload--progress-bar").style.width = "0";
    },

    showError: function(component, message) {
      var error = document.createElement("small");

      error.className = "error";
      error.textContent = message;
      component.querySelector(".js-cover-video-upload--errors").appendChild(error);
    },

    clearErrors: function(component) {
      component.querySelector(".js-cover-video-upload--errors").innerHTML = "";
    }
  };
}).call(this);
