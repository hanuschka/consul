(function() {
  "use strict";
  App.Followable = {
    update: function(followable_id, button, notice) {
      var holder = $("#" + followable_id + " .js-follow");
      var held = holder.find(document.activeElement).length > 0;

      // The answer brings its own .js-follow: only what is in it goes into the holder.
      var fresh = $($.parseHTML($.trim(button || "")) || []);
      var inner = fresh.filter(".js-follow");

      holder.empty().append(inner.length ? inner.first().contents() : fresh);

      // The button of the redesign: right after the click it shows where it stands, not
      // yet the way back, and the keyboard focus stays on it.
      if (holder.find(".js-follow-button").length) {
        holder.addClass("-settling");

        if (held) {
          holder.find(".js-follow-button").first().trigger("focus");
        }
      }

      this.notify(notice);
    },

    // A toast goes through the toast code, so it is read out, can be closed and leaves
    // by itself. The old notice is put on the page as before.
    notify: function(notice) {
      var parsed = $($.parseHTML($.trim(notice || "")) || []);
      var stack = parsed.filter(".js-toast-stack").add(parsed.find(".js-toast-stack")).first();
      var toasts = stack.find(".js-flash-message");
      var existing = $(".js-toast-stack").first();

      if (stack.length && App.FlashMessages) {
        if (existing.length) {
          existing.append(toasts);
        } else {
          $("body").append(stack);
        }

        App.FlashMessages.raise();
        App.FlashMessages.announce(toasts);
        App.FlashMessages.bindToasts(toasts);
      } else if ($("[data-alert]").length > 0) {
        $("[data-alert]").replaceWith(notice);
      } else {
        $("body").append(notice);
      }
    }
  };

  // The button offers to stop following once the pointer or the focus has left it.
  ["mouseout", "focusout"].forEach(function(type) {
    document.addEventListener(type, function(event) {
      var button = event.target.closest ? event.target.closest(".js-follow-button") : null;

      if (button && !button.contains(event.relatedTarget)) {
        $(button).closest(".js-follow.-settling").removeClass("-settling");
      }
    });
  });

  // One click, one request.
  $(document).on("ajax:beforeSend", ".dt-follow-form", function() {
    if ($(this).data("sent")) {
      return false;
    }

    $(this).data("sent", true);
  });

  $(document).on("ajax:error", ".dt-follow-form", function() {
    $(this).data("sent", false);
  });
}).call(this);
