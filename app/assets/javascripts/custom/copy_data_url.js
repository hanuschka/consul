(function() {
  "use strict";
  App.CopyDataUrl = {
    SHOWN_MS: 2500,

    // One listener on the document: a control that a response puts on the page later (the
    // places to share after a support) works without being bound again. The name keeps a
    // second page load from adding a second listener.
    initialize: function() {
      $(document).off("click.copyDataUrl").on("click.copyDataUrl", ".js-copy-data-url", function(event) {
        event.preventDefault();
        App.CopyDataUrl.copy(this);
      });
    },

    // Copies the address the control carries and, once the browser has taken it, lets the
    // control say so.
    copy: function(element) {
      var url = $(element).data("url");

      if (!navigator.clipboard || !navigator.clipboard.writeText) {
        return;
      }

      navigator.clipboard.writeText(url).then(function() {
        App.CopyDataUrl.confirm(element);
      }, function() {});
    },

    // The class -copied is for the eye, the sentence in the status line beside the
    // control for screen readers. Both leave again after a moment.
    confirm: function(element) {
      var control = $(element);
      var text = control.data("copied-text");
      var status = control.siblings(".js-copy-data-url-status");

      if (!text) {
        return;
      }

      window.clearTimeout(control.data("copiedTimer"));
      control.addClass("-copied");
      status.text(text);

      control.data("copiedTimer", window.setTimeout(function() {
        control.removeClass("-copied");
        status.text("");
      }, App.CopyDataUrl.SHOWN_MS));
    }
  };
}).call(this);
