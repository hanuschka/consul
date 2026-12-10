(function() {
  "use strict";
  App.Comments = {
    add_comment: function(parent_selector, response_html) {
      var list = $(parent_selector + " .comment-list:first");
      var was_hidden = !list.is(":visible");
      var added = $(response_html);

      list.prepend(added).show("slow");
      $(parent_selector + " .responses-count:first").removeClass("collapsed");
      this.update_comments_count();
      this.point_out(added, was_hidden ? 650 : 0);
    },

    // On the comment sheet of the redesign the comment somebody just wrote is pointed
    // out: a tint that fades, into view where it is not, and a sentence for screen
    // readers.
    point_out: function(added, delay) {
      var comment = added.find(".dt-comment").addBack(".dt-comment").first();
      var status = $(".js-comment-sheet-status").first();

      if (!comment.length) {
        return;
      }

      comment.addClass("-fresh");
      window.setTimeout(function() {
        comment.removeClass("-fresh");
      }, 4200);

      window.setTimeout(function() {
        var box = comment[0].getBoundingClientRect();
        var calm = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;

        if (box.top < 96 || box.bottom > window.innerHeight - 96) {
          comment[0].scrollIntoView({ block: "center", behavior: calm ? "auto" : "smooth" });
        }
      }, delay);

      if (status.length) {
        status.text("");
        window.setTimeout(function() {
          status.text(status.data("published"));
        }, 150);
      }
    },

    update_comments_count: function() {
      $(".js-comments-count").each(function() {
        var new_val;
        new_val = $(this).text().trim().replace(/\d+/, function(match) {
          return parseInt(match, 10) + 1;
        });
        $(this).text(new_val);
      });
    },

    update_responses_count: function(comment_id, responses_count_html) {
      $(comment_id + "_reply .responses-count").html(responses_count_html);
    },

    display_error: function(field_with_errors, error_html) {
      $(error_html).insertAfter($("" + field_with_errors));
    },

    reset_form: function(parent_selector) {
      var form_container;

      form_container = $(parent_selector + " .comment-form:first");
      form_container.find("textarea").val("");

      if (parent_selector !== "") {
        form_container.hide();
      }
    },

    toggle_form: function(id) {
      $("#js-comment-form-" + id).toggle();
    },

    toggle_comments: function(el) {
      $(el).closest(".comment").find(".comment-list:first").toggle("slow");
      $(el).closest(".responses-count").toggleClass("collapsed");
      return false;
    },

    initialize: function() {
      $("body .js-hide-comment-replies-by-default").each(function() {
        App.Comments.toggle_comments(this);
      });

      $("body").on("click", ".js-add-comment-link", function() {
        App.Comments.toggle_form($(this).data().id);
        return false;
      });

      $("body").on("click", ".js-toggle-children", function() {
        App.Comments.toggle_comments(this);
        return false;
      });
    }
  };
}).call(this);
