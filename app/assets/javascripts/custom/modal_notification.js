(function() {
  "use strict";

  // The notice of the administration (Shared::ModalNotificationComponent): opens once per
  // person, notice and browser session, a link in it closes it. Closing is App.DtWindow's.
  App.ModalNotification = {
    showModal: function() {
      var dialog = document.getElementById("currentModalNotification");
      var cookieName;

      if (!dialog || !dialog.showModal) {
        return;
      }

      // A session cookie, under a name of its own: the year-long "modalNotification<id>"
      // cookies set before must not keep hiding the notice.
      cookieName = "modalNotificationSession" + dialog.getAttribute("data-modal-notification-id");
      if (App.Cookies.getCookie(cookieName) === "seen") {
        return;
      }

      App.Cookies.saveCookie(cookieName, "seen");
      App.ModalNotification.name(dialog);
      App.DtWindow.open(dialog);

      $(dialog).find("a").on("click", function() {
        dialog.close();
      });
    },

    // A notice without a title is named by the first heading of its content, if there is one.
    name: function(dialog) {
      var heading = dialog.querySelector(".dt-poll-gate--content :is(h1, h2, h3, h4)");

      if (dialog.hasAttribute("aria-labelledby") || !heading) {
        return;
      }

      heading.id = heading.id || "currentModalNotification-title";
      dialog.removeAttribute("aria-label");
      dialog.setAttribute("aria-labelledby", heading.id);
    },

    initialize: function() {
      App.ModalNotification.showModal();
    }
  };
}).call(this);
