(function() {
  "use strict";

  // The notice of the administration (Shared::ModalNotificationComponent): opens once per
  // person and notice, a link in it closes it. Closing is App.DtWindow's.
  App.ModalNotification = {
    showModal: function() {
      var dialog = document.getElementById("currentModalNotification");
      var cookieName;

      if (!dialog || !dialog.showModal) {
        return;
      }

      cookieName = "modalNotification" + dialog.getAttribute("data-modal-notification-id");
      if (App.Cookies.getCookie(cookieName) === "seen") {
        return;
      }

      App.Cookies.saveCookie(cookieName, "seen", 365);
      App.ModalNotification.name(dialog);
      App.DtWindow.open(dialog);

      $(dialog).find("a").on("click", function() {
        dialog.close();
      });
    },

    // The first heading of the content names the window, if there is one.
    name: function(dialog) {
      var heading = dialog.querySelector(".dt-poll-gate--content :is(h1, h2, h3, h4)");

      if (!heading) {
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
