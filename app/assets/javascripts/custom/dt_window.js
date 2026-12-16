(function() {
  "use strict";

  // The windows in the look of Shared::GateWindowComponent that only show something: the
  // notice of the administration in the footer, the warning of a category in the report
  // form, the sign-in by SMS. Each is a native dialog with the class js-dt-window, opened
  // by its own script. Here they close: the close button and any js-dt-window-close, a
  // click beside the window and Escape (the browser). The browser gives the focus back to
  // where it was when the window opened.
  App.DtWindow = {
    pressedOn: null,

    initialize: function() {
      $(document).off(".dtWindow");
      $(document).on("click.dtWindow", ".js-dt-window-close", App.DtWindow.onClose);
      $(document).on("mousedown.dtWindow", ".js-dt-window", function(event) {
        App.DtWindow.pressedOn = event.target;
      });
      $(document).on("click.dtWindow", ".js-dt-window", App.DtWindow.onBackdrop);
    },

    destroy: function() {
      $(document).off(".dtWindow");
      Array.prototype.forEach.call(document.querySelectorAll(".js-dt-window[open]"), function(dialog) {
        dialog.close();
      });
    },

    open: function(dialog) {
      if (!dialog || !dialog.showModal) {
        return false;
      }
      if (!dialog.open) {
        dialog.showModal();
      }

      return true;
    },

    onClose: function() {
      var dialog = this.closest("dialog");

      if (dialog && dialog.open) {
        dialog.close();
      }
    },

    // A click on the dark beside the window closes it; one that began inside (a marked
    // text) or lands on the padding of the window does not.
    onBackdrop: function(event) {
      var box = this.getBoundingClientRect();
      var outside = event.clientX < box.left || event.clientX > box.right ||
                    event.clientY < box.top || event.clientY > box.bottom;

      if (event.target === this && App.DtWindow.pressedOn === this && outside) {
        this.close();
      }
    }
  };
}).call(this);
