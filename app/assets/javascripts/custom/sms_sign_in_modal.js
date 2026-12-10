(function() {
  "use strict";

  App.SmsSignInModal = {
    modalId: "sms-sign-in-modal",

    initialize: function() {
      if (this.bound) return;

      this.bound = true;

      const $document = $(document);

      $document.on("click", "a.js-sms-sign-in", this.handleClick.bind(this));
      $document.on("turbolinks:before-cache", this.destroy.bind(this));
    },

    handleClick: function(event) {
      if (event.which > 1 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;

      event.preventDefault();

      const href = event.currentTarget.href;

      $.ajax({ url: href, dataType: "script" }).fail(function() {
        window.location.href = href;
      });
    },

    // The window (users/sms_sessions/_modal) is the native dialog of the other windows; it
    // closes through App.DtWindow and gives the focus back to the link that opened it.
    show: function(containerHtml, contentHtml, focusId) {
      let modal = document.getElementById(this.modalId);

      if (!modal) {
        $(containerHtml).appendTo("body");
        modal = document.getElementById(this.modalId);
      }

      $(modal).find(".js-sms-sign-in-modal-content").html(contentHtml);
      App.DtWindow.open(modal);

      const field = document.getElementById(focusId);

      if (field) {
        field.focus();
      }
    },

    destroy: function() {
      const modal = document.getElementById(this.modalId);

      if (!modal) return;

      if (modal.open) {
        modal.close();
      }

      modal.remove();
    }
  };
}).call(this);
