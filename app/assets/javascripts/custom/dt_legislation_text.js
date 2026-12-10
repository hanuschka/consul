// The text participation of a project page in the new design (galerie/textbeteiligung,
// Tobias 06.12.2026). The comments of a passage stand in the column beside the text; on a phone
// and a tablet they open in a window from below and the text stays behind it. A selection in the
// text gets the button „Diese Stelle kommentieren“ (at the bottom of a phone, below the selection
// on a desktop) instead of the small button of the annotator, which a finger does not reach and
// which collides with the browser's own menu for a selection. App.LegislationAnnotatable keeps
// loading and saving the passages and hands the column over to this script.
(function() {
  "use strict";

  var WIDE = "(min-width: 1024px)";
  var HEADER = "X-Dt-Text";

  App.DtLegislationText = {
    initialized: false,
    trigger: null,
    range: null,
    selecting: false,

    active: function() {
      return $(".dt-text .legislation-annotatable").length > 0;
    },

    // Below 1024 pixels the comments open in the window from below.
    sheet: function() {
      return !window.matchMedia(WIDE).matches;
    },

    root: function() {
      return $(".dt-text");
    },

    thread: function() {
      return $(".js-dt-text-thread");
    },

    baseUrl: function() {
      return $(".dt-text .legislation-annotatable").data("legislation-annotatable-base-url");
    },

    // A click on a passage, or the passage named in the address (#annotation-id-3).
    openPassage: function(element) {
      this.loadPassage($(element).data("annotation-id"), element);
    },

    loadPassage: function(id, trigger) {
      $("[data-annotation-id]").removeClass("current-annotation");
      $(".dt-text [data-annotation-id='" + id + "']").addClass("current-annotation");
      this.open(trigger || $(".dt-text [data-annotation-id='" + id + "']").get(0));
      this.loading();

      $.ajax({
        method: "GET",
        url: this.baseUrl() + "/annotations/" + id + "/comments",
        dataType: "script",
        headers: this.headers()
      });
    },

    headers: function() {
      var headers = {};

      headers[HEADER] = "1";
      return headers;
    },

    loading: function() {
      var $box = $("#comments-box");

      $box.empty().append($("<p class='dt-text--loading' role='status'></p>").text($box.data("loading")));
    },

    // Answer of annotations#comments: the passage and its comments.
    showThread: function(html, annotationId) {
      var $box = $("#comments-box");

      $box.html(html);
      if (this.thread().prop("hidden")) {
        this.open($(".dt-text [data-annotation-id='" + annotationId + "']").get(0));
      }
      $(".dt-text [data-annotation-id='" + annotationId + "']").addClass("current-annotation");
      this.focusPanel();
      this.fitColumn();
    },

    // A passage just selected (the annotator's editor): the field to comment on it.
    newPassage: function(annotation) {
      var self = this;
      var url = this.baseUrl();
      var quote = $.trim(annotation.quote || "");

      this.open($(".dt-text .legislation-annotatable").get(0));
      this.loading();

      $.ajax({
        method: "GET",
        url: url + "/annotations/new",
        dataType: "script",
        headers: this.headers()
      }).done(function() {
        var $form = $("#new_legislation_annotation");

        $(".js-dt-text-new-quote").text(quote.length > 220 ? quote.slice(0, 220) + " …" : quote);
        if (!$form.length) {
          return;
        }

        $form.find("#legislation_annotation_quote").val(annotation.quote);
        $form.find("#legislation_annotation_ranges").val(JSON.stringify(annotation.ranges));
        App.LegislationAnnotatable.highlight("#7fff9a");
        $form.find("textarea").trigger("focus");

        $form.on("ajax:complete", function(event, data) {
          if (data.status === 200) {
            App.LegislationAnnotatable.remove_highlight();
            App.LegislationAnnotatable.app.annotations.runHook("annotationCreated", [data.responseJSON]);
            self.loadPassage(data.responseJSON.id);
          } else {
            $form.find(".dt-text--new-error").remove();
            $form.find("label").addClass("error");
            $("<small class='error dt-text--new-error' role='alert'></small>")
              .text(data.responseJSON ? data.responseJSON[0] : "")
              .insertAfter($form.find("textarea"));
          }
        });
      });
    },

    // Answer of annotations#new: the field for a passage just selected.
    showNewPassage: function(html) {
      var back = encodeURIComponent(window.location.pathname + window.location.search);

      $("#comments-box").html(html);
      $("#comments-box .dt-comment-gate a").each(function() {
        var separator = this.href.indexOf("?") === -1 ? "?" : "&";

        this.href = this.href + separator + "intended_path=" + back;
      });
      this.fitColumn();
    },

    // On a wide screen the column runs along beside the text. Near the end of a short text it
    // is pushed up behind the head of the page; then the page moves up until it is whole.
    fitColumn: function() {
      var column = $(".dt-text--column").get(0);
      var top, wanted;

      if (this.sheet() || !column) {
        return;
      }
      top = column.getBoundingClientRect().top;
      wanted = parseFloat(window.getComputedStyle(column).top) || 0;
      if (top < wanted - 1) {
        window.scrollBy({
          top: top - wanted,
          behavior: window.matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
        });
      }
    },

    // The column or the window shows a passage (or the field for a new one).
    open: function(trigger) {
      var $thread = this.thread();

      this.trigger = trigger || document.activeElement;
      this.hideCommentButton();
      $(".js-dt-text-overview").prop("hidden", true);
      $thread.prop("hidden", false);

      if (this.sheet()) {
        $thread.attr({ role: "dialog", "aria-modal": "true" }).addClass("-sheet");
        $(".js-dt-text-backdrop").prop("hidden", false);
        $("html").addClass("dt-text-sheet-open");
      } else {
        $thread.removeAttr("role aria-modal").removeClass("-sheet");
      }
      this.focusPanel();
    },

    focusPanel: function() {
      var $thread = this.thread();

      if (!$thread.prop("hidden")) {
        $thread.find(".js-dt-text-close").trigger("focus");
      }
    },

    close: function() {
      var $thread = this.thread();
      var trigger = this.trigger;

      if (!$thread.length || $thread.prop("hidden")) {
        return;
      }

      $thread.prop("hidden", true).removeAttr("role aria-modal").removeClass("-sheet");
      $(".js-dt-text-backdrop").prop("hidden", true);
      $("html").removeClass("dt-text-sheet-open");
      $(".js-dt-text-overview").prop("hidden", false);
      $("#comments-box").empty();
      $("[data-annotation-id]").removeClass("current-annotation");
      App.LegislationAnnotatable.remove_highlight();
      this.trigger = null;

      if (trigger && document.body.contains(trigger) && $(trigger).is(":visible")) {
        trigger.focus();
      }
    },

    // Every marked passage can be reached and opened with the keyboard.
    decorate: function() {
      $(".dt-text .annotator-hl[data-annotation-id]").each(function() {
        if (!this.hasAttribute("tabindex")) {
          this.setAttribute("tabindex", "0");
          this.setAttribute("role", "button");
          this.setAttribute("aria-describedby", "dt-text-passage-description");
        }
      });
    },

    // A selection in the text shows the button „Diese Stelle kommentieren“ (instead of the
    // annotator's small one, Tobias 06.12.2026). Phone and tablet: at the bottom of the screen.
    // Desktop: below the end of the selection, clear of the browser's own menu above it, and only
    // once the mouse button is up.
    onSelectionChange: function() {
      var selection = window.getSelection();
      var text = $(".dt-text .legislation-annotatable").get(0);
      var range;

      if (!text || this.selecting || (this.sheet() && !this.thread().prop("hidden"))) {
        return;
      }

      if (selection.isCollapsed || selection.rangeCount === 0) {
        this.hideCommentButton();
        return;
      }

      range = selection.getRangeAt(0);
      if (!text.contains(range.commonAncestorContainer) || $.trim(selection.toString()) === "") {
        this.hideCommentButton();
        return;
      }

      this.range = range.cloneRange();
      this.showCommentButton();
    },

    showCommentButton: function() {
      var $button = $(".js-dt-text-comment-this");
      var lines, last, root, text, width, left;

      if (this.sheet()) {
        $button.removeClass("-floating").css({ left: "", top: "" }).prop("hidden", false);
        return;
      }

      lines = $.grep(this.range.getClientRects(), function(rect) {
        return rect.width > 0;
      });
      last = lines[lines.length - 1] || this.range.getBoundingClientRect();
      root = this.root().get(0).getBoundingClientRect();
      text = $(".dt-text .legislation-annotatable").get(0).getBoundingClientRect();

      $button.addClass("-floating").prop("hidden", false);
      width = $button.outerWidth();
      left = Math.min(Math.max(last.right, text.left + width / 2), text.right - width / 2);
      $button.css({ left: left - root.left, top: last.bottom - root.top + 10 });
    },

    hideCommentButton: function() {
      $(".js-dt-text-comment-this").prop("hidden", true);
    },

    // The annotator reads the selection when a mouse button goes up and then offers its own
    // button; both happen here at once.
    commentSelection: function() {
      var selection = window.getSelection();
      var box;

      if (!this.range) {
        return;
      }

      selection.removeAllRanges();
      selection.addRange(this.range);
      box = this.range.getBoundingClientRect();
      this.trigger = $(".dt-text .legislation-annotatable").get(0);

      $(document.body).trigger($.Event("mouseup", {
        which: 1,
        pageX: box.left + window.pageXOffset,
        pageY: box.bottom + window.pageYOffset
      }));
      $(".annotator-adder button").trigger("click");
      // The annotator holds the passage now; a selection left standing would bring the button back.
      selection.removeAllRanges();
      this.hideCommentButton();
      this.range = null;
    },

    // Inside the window from below the keyboard stays in the window.
    keepFocus: function(event) {
      var $thread = this.thread();
      var focusable, first, last;

      if (!$thread.hasClass("-sheet") || $thread.prop("hidden")) {
        return;
      }

      focusable = $thread.find("a[href], button, textarea, input, select, [tabindex='0']").filter(":visible");
      first = focusable.get(0);
      last = focusable.get(focusable.length - 1);

      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    },

    toggleHelp: function() {
      var $help = $("#dt-text-help");
      var open = $help.prop("hidden");
      var video = $help.find(".js-dt-text-help-video").get(0);
      var reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

      $help.prop("hidden", !open);
      $(".js-dt-text-help-toggle").attr("aria-expanded", open ? "true" : "false");
      $(".dt-text--bar .js-dt-text-help-toggle").toggleClass("-active", open);

      if (video) {
        if (open && !reduced) {
          video.play().catch(function() {});
        } else if (!open) {
          video.pause();
        }
      }
      if (open) {
        $help.find(".dt-text--help-close").trigger("focus");
      } else {
        $(".dt-text--bar .js-dt-text-help-toggle").trigger("focus");
      }
    },

    initialize: function() {
      var self = this;

      if (this.initialized) {
        return;
      }
      this.initialized = true;

      $(document).on("click", ".js-dt-text-close, .js-dt-text-backdrop", function(event) {
        event.preventDefault();
        self.close();
      });

      $(document).on("keydown", function(event) {
        if (event.key === "Escape" && self.active() && !$(".js-dt-text-comment-this").prop("hidden")) {
          self.hideCommentButton();
        } else if (event.key === "Escape" && self.active() && !self.thread().prop("hidden")) {
          self.close();
        } else if (event.key === "Tab") {
          self.keepFocus(event);
        }
      });

      $(document).on("keydown", ".dt-text .annotator-hl[data-annotation-id]", function(event) {
        if (event.key === "Enter" || event.key === " ") {
          event.preventDefault();
          event.stopPropagation();
          $(this).trigger("click");
        }
      });

      $(document).on("click", ".js-dt-text-toc-toggle", function() {
        var $toc = $(this).closest(".js-dt-text-toc");
        var open = !$toc.hasClass("-open");

        $toc.toggleClass("-open", open);
        $(this).attr("aria-expanded", open ? "true" : "false");
      });

      $(document).on("click", ".js-dt-text-help-toggle", function() {
        self.toggleHelp();
      });

      document.addEventListener("selectionchange", function() {
        if (self.active()) {
          self.onSelectionChange();
        }
      });

      // With the mouse the button waits until the selection is done.
      $(document).on("mousedown", ".dt-text .legislation-annotatable", function(event) {
        if (event.which === 1 && !self.sheet()) {
          self.selecting = true;
          self.hideCommentButton();
        }
      });
      $(document).on("mouseup", function() {
        if (self.selecting) {
          self.selecting = false;
          window.setTimeout(function() {
            if (self.active()) {
              self.onSelectionChange();
            }
          }, 0);
        }
      });
      $(window).on("resize", function() {
        if (self.active() && !self.sheet()) {
          self.hideCommentButton();
        }
      });

      // The button must not take the selection away before it is read.
      $(document).on("mousedown touchstart", ".js-dt-text-comment-this", function(event) {
        event.preventDefault();
      });
      $(document).on("click", ".js-dt-text-comment-this", function(event) {
        event.preventDefault();
        self.commentSelection();
      });

      // Sorting and further pages of a passage's comments load back into the column.
      $(document).on("ajax:beforeSend", ".js-dt-text-thread a[data-remote]", function(event, xhr) {
        if (this.href.indexOf("/annotations/") !== -1) {
          xhr.setRequestHeader(HEADER, "1");
        }
      });

      // Another page, section or version: nothing of the window stays. The layouts switch the
      // Turbolinks cache off, so turbolinks:before-cache never comes; the html element stays.
      $(document).on("turbolinks:visit turbolinks:load", function(event) {
        if (event.type === "turbolinks:visit" || !self.active() || self.thread().prop("hidden")) {
          $("html").removeClass("dt-text-sheet-open");
        }
        self.hideCommentButton();
        self.range = null;
      });

      new MutationObserver(function() {
        if (self.active()) {
          self.decorate();
        }
      }).observe(document.documentElement, { childList: true, subtree: true });
    }
  };
}).call(this);
