(function() {
  "use strict";

  // Signing in on the page the visitor is on. A link with the class js-auth-window (the
  // helpers of LinksHelper set it) is fetched as a script; the answer puts its form into
  // one window over the page (users/auth_window/_modal, a native dialog in the look of
  // Shared::GateWindowComponent). The forms answer with a script again: the next step, or
  // on to where the visitor wanted. Without this script every link leads to its page.
  App.AuthWindow = {
    windowId: "auth-window",

    initialize: function() {
      var auth = App.AuthWindow;

      $(document).off(".authWindow");
      $(document).on("click.authWindow", "a.js-auth-window", auth.onLink);
      $(document).on("click.authWindow", "#auth-window .js-poll-gate-close", auth.close);
      $(document).on("click.authWindow", "#auth-window a.js-sms-sign-in", auth.close);
      $(document).on("ajax:beforeSend.authWindow", "#auth-window form", auth.onSend);
      $(document).on("ajax:error.authWindow", "#auth-window form", auth.onError);
    },

    // Before Turbolinks keeps the page: a kept page must not come back with an open window.
    destroy: function() {
      var dialog = App.AuthWindow.dialog();

      $(document).off(".authWindow");
      if (!dialog) {
        return;
      }
      if (dialog.open) {
        dialog.close();
      }
      dialog.remove();
    },

    dialog: function() {
      return document.getElementById(App.AuthWindow.windowId);
    },

    // A click with a modifier key or the middle button opens the page in a new tab, as ever.
    onLink: function(event) {
      if (event.which > 1 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) {
        return;
      }

      event.preventDefault();
      // The browser gives the focus back to this link when the window closes.
      this.focus();
      App.AuthWindow.open(this.href);
    },

    open: function(url) {
      $.ajax({ url: url, dataType: "script" }).fail(function() {
        window.location.href = url;
      });
    },

    // Called by the answers of the server. Another window that is open (the one of a poll,
    // the sign-in by SMS) gives way: two modal windows above each other trap the keyboard.
    show: function(containerHtml, contentHtml, focusId) {
      var dialog = App.AuthWindow.dialog();
      var field;

      Array.prototype.forEach.call(
        document.querySelectorAll("dialog.js-poll-gate[open], dialog.js-dt-window[open]"),
        function(other) {
          if (other !== dialog) {
            other.close();
          }
        }
      );

      if (!dialog) {
        $(containerHtml).appendTo("body");
        dialog = App.AuthWindow.dialog();
      }

      $(dialog).find(".js-auth-window-content").html(contentHtml);
      App.DtWindow.open(dialog);

      field = document.getElementById(focusId);
      if (field) {
        field.focus();
      }
    },

    close: function() {
      var dialog = App.AuthWindow.dialog();

      if (dialog && dialog.open) {
        dialog.close();
      }
    },

    // After success. Without a target, or with the page the visitor is on (apart from the
    // anchor), the page is drawn again at the place it was left: assigning the same address
    // with another anchor would only scroll and keep the signed-out page.
    proceed: function(path) {
      var here = window.location.pathname + window.location.search;

      if (path && path.split("#")[0] !== here) {
        window.location.href = path;
        return;
      }

      App.PollGate.keepPlace();
      window.location.reload();
    },

    onSend: function() {
      var box = App.AuthWindow.errors();

      if (box) {
        box.hidden = true;
        box.textContent = "";
      }
    },

    // Devise answers a sign-in that failed with 401 and its message as text. Anything else
    // (the session ran out, the server is unreachable) gets the general sentence.
    onError: function(event, xhr) {
      var dialog = App.AuthWindow.dialog();
      var box = App.AuthWindow.errors();

      if (!box) {
        return;
      }

      if (xhr && xhr.status === 401 && xhr.responseText) {
        box.textContent = xhr.responseText;
      } else {
        box.textContent = dialog.getAttribute("data-failed");
      }
      box.hidden = false;
      box.focus();
    },

    errors: function() {
      var dialog = App.AuthWindow.dialog();

      return dialog ? dialog.querySelector(".js-auth-window-errors") : null;
    }
  };
}).call(this);
