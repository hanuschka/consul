(function() {
  "use strict";

  App.FlashMessages = {
    ANNOUNCE_DELAY: 100,
    AUTO_DISMISS_MS: 5000,
    EXIT_MS: 180,
    COLLAPSE_MS: 180,

    initialize: function() {
      var $toasts = $(".js-flash-message");
      if (!$toasts.length) return;

      this.raise();
      this.announce($toasts);
      this.bindToasts($toasts);
    },

    showFromTemplate: function(template) {
      var $renderedStack = $(template.content.firstElementChild.cloneNode(true));
      var $toasts = $renderedStack.find(".js-flash-message");
      var $existingStack = $(".js-toast-stack").first();

      if ($existingStack.length) {
        $existingStack.append($toasts);
      } else {
        $("body").append($renderedStack);
      }

      this.raise();
      this.announce($toasts);
      this.bindToasts($toasts);
    },

    // Lifts the stack into the browser's top layer: above every z-index of the page
    // and above windows opened with showModal(). While such a window is open,
    // everything outside it is inert, so the stack moves into it for that time.
    // Browsers without popovers keep the stack where it is, on its z-index.
    raise: function() {
      var stack = document.querySelector(".js-toast-stack");
      if (!stack || typeof stack.showPopover !== "function") return;

      var modal = this.openModal();
      if (modal && stack.parentNode !== modal) {
        this.moveInto(stack, modal);
      }

      if (stack.getAttribute("popover") !== "manual") {
        stack.setAttribute("popover", "manual");
      }
      if (!stack.matches(":popover-open")) {
        stack.showPopover();
      }
    },

    openModal: function() {
      var dialogs = document.querySelectorAll("dialog[open]");

      for (var i = dialogs.length - 1; i >= 0; i--) {
        if (dialogs[i].matches(":modal")) return dialogs[i];
      }
      return null;
    },

    // A marker keeps the place of the stack in the page: the offsets in
    // custom_new_design/_base.scss depend on where it stands.
    moveInto: function(stack, modal) {
      var self = this;

      if (!this.marker || !this.marker.isConnected) {
        this.marker = document.createComment("toast-stack");
        stack.parentNode.insertBefore(this.marker, stack);
      }
      modal.appendChild(stack);
      $(modal).one("close", function() {
        self.moveBack(stack);
      });
    },

    moveBack: function(stack) {
      if (!stack.isConnected) return;

      if (this.marker && this.marker.isConnected) {
        this.marker.parentNode.replaceChild(stack, this.marker);
      } else {
        document.body.appendChild(stack);
      }
      this.marker = null;
      this.raise();
    },

    // Mirror toast text into a visually-hidden live region so screen readers
    // announce it without the toast stealing focus.
    announce: function($toasts) {
      setTimeout(function() {
        var $polite = $(".js-flash-live-region");
        var $assertive = $(".js-flash-alert-region");

        $toasts.each(function() {
          var $toast = $(this);
          var text = $.trim($toast.find(".toast__text").text());
          var $region = $toast.data("live") === "assertive" ? $assertive : $polite;
          $region.append($("<div></div>").text(text));
        });
      }, App.FlashMessages.ANNOUNCE_DELAY);
    },

    bindToasts: function($toasts) {
      var self = this;

      $toasts.each(function() {
        var $toast = $(this);

        $toast.on("click", ".js-toast-close", function() {
          self.dismiss($toast);
        });

        $toast.on("keydown", function(event) {
          if (event.key === "Escape" || event.keyCode === 27) {
            self.dismiss($toast);
          }
        });

        if ($toast.data("autodismiss") === true) {
          self.scheduleDismiss($toast);
          $toast.on("mouseenter focusin", function() {
            self.cancelDismiss($toast);
          });
          $toast.on("mouseleave focusout", function() {
            self.scheduleDismiss($toast);
          });
        }
      });
    },

    // How long a message stays is set per kind in layouts/_toast_stack.
    lifetime: function($toast) {
      return parseInt($toast.data("dismissAfter"), 10) || this.AUTO_DISMISS_MS;
    },

    scheduleDismiss: function($toast) {
      var self = this;
      this.cancelDismiss($toast);
      var timer = setTimeout(function() {
        self.dismiss($toast);
      }, this.lifetime($toast));
      $toast.data("dismissTimer", timer);
    },

    cancelDismiss: function($toast) {
      var timer = $toast.data("dismissTimer");
      if (timer) {
        clearTimeout(timer);
        $toast.removeData("dismissTimer");
      }
    },

    dismiss: function($toast) {
      var self = this;

      this.cancelDismiss($toast);
      if ($toast.hasClass("toast--leaving")) return;

      $toast.addClass("toast--leaving");
      setTimeout(function() {
        self.collapse($toast);
      }, this.EXIT_MS);
    },

    // The message is invisible by now. If others lie below it, its gap closes softly
    // instead of letting them jump.
    collapse: function($toast) {
      var toast = $toast[0];

      if (!$toast.nextAll(".js-flash-message").length) {
        $toast.remove();
        return;
      }

      toast.style.height = toast.offsetHeight + "px";
      void toast.offsetHeight; // the pinned height has to be laid out before it can run to nothing
      $toast.addClass("toast--collapsing");
      setTimeout(function() {
        $toast.remove();
      }, this.COLLAPSE_MS);
    }
  };

  // A window opened with showModal() while messages are showing would cover them.
  $(function() {
    document.addEventListener("toggle", function(event) {
      var target = event.target;

      if (target && target.tagName === "DIALOG" && event.newState === "open" && $(".js-flash-message").length) {
        App.FlashMessages.raise();
      }
    }, true);
  });
}).call(this);
