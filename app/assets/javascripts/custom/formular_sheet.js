(function() {
  "use strict";

  // The formular of a phase in the new design (FormularAnswers::SheetComponent, decided
  // 06.12.2026, see galerie/formulare/ENTSCHEIDUNGEN.md). The card "Vor dem Absenden" ticks
  // every required entry that is filled in; on a phone the short block above the button names
  // what is still open. An entry the server sent back loses its mark as soon as somebody
  // changes it. The links of the card and of the summary of errors lead to the field.
  // The upload field opens the file window with one tap and takes an empty row away again.
  // Everything hangs on the document, so it also works in a phase that was loaded later and
  // in the form the server sends back after an error. Without scripts the form is a plain
  // form and the card shows what the server knew.
  App.FormularSheet = {
    ROOT: ".js-formular-sheet",
    bound: false,

    bind: function() {
      var sheet = App.FormularSheet;

      if (sheet.bound) {
        return;
      }

      sheet.bound = true;

      $(document).on("input.formularSheet change.formularSheet", sheet.ROOT, function(event) {
        sheet.onEdit(this, event.target);
      });
      $(document).on("click.formularSheet", sheet.ROOT + " .js-formular-jump", function(event) {
        sheet.onJump(event, this);
      });
      // The upload field is a link that acts as a button: the space bar presses it as well.
      $(document).on("keydown.formularSheet", sheet.ROOT + " .js-formular-upload-add", function(event) {
        if (event.key === " " || event.key === "Spacebar") {
          event.preventDefault();
          this.click();
        }
      });
      $(document).on("cocoon:after-insert.formularSheet", sheet.ROOT, function(event, row) {
        sheet.onRowAdded(this, row);
      });
      $(document).on("cocoon:after-remove.formularSheet", sheet.ROOT, function() {
        sheet.later(this);
      });
      // Before the scripts of the upload take the row out of the page: afterwards the link
      // no longer knows which field it belonged to.
      document.addEventListener("click", function(event) {
        var link = event.target.closest ? event.target.closest(".action-remove a") : null;
        var root = link ? link.closest(sheet.ROOT) : null;

        if (root) {
          sheet.onRemove(root, link.closest(".js-formular-upload"));
        }
      }, true);
      $(document).on("click.formularSheet", sheet.ROOT + " a.remove-cached-attachment", function(event) {
        sheet.onCachedRemoved(event, this);
      });
      $(document).on("fileuploaddone.formularSheet fileuploadfail.formularSheet", sheet.ROOT, function(event) {
        sheet.onUploaded(this, event.target, event.type === "fileuploaddone");
      });
    },

    texts: function(root) {
      try {
        return JSON.parse(root.getAttribute("data-formular-texts")) || {};
      } catch (error) {
        return {};
      }
    },

    fill: function(pattern, values) {
      return String(pattern || "").replace(/%\{(\w+)\}/g, function(match, name) {
        return values[name] === undefined ? match : values[name];
      });
    },

    block: function(root, key) {
      return $(root).find(".formular-field").filter(function() {
        return this.getAttribute("data-formular-field") === key;
      })[0];
    },

    rows: function(block) {
      return $(block).find(".formular-upload-row").filter(function() {
        return this.style.display !== "none";
      });
    },

    stored: function(row) {
      var cached = $(row).find("input[name$='[cached_attachment]']").val();
      var id = $(row).find("input[name$='[id]']").val();

      return !!(cached || id);
    },

    filled: function(block) {
      var sheet = App.FormularSheet;
      var kind = block.getAttribute("data-kind");

      if (kind === "image" || kind === "document") {
        return sheet.rows(block).filter(function() {
          return sheet.stored(this);
        }).length > 0;
      }

      // A multiple choice is filled in as soon as one of its boxes is ticked.
      if (kind === "checkbox") {
        return $(block).find("[data-formular-input]:checked").length > 0;
      }

      return $.trim($(block).find("[data-formular-input]").val() || "") !== "";
    },

    state: function(root, key) {
      var block = App.FormularSheet.block(root, key);

      if (!block) {
        return "open";
      }

      if (block.classList.contains("-invalid")) {
        return "error";
      }

      return App.FormularSheet.filled(block) ? "done" : "open";
    },

    // After the scripts of the upload have written what they know.
    later: function(root) {
      window.setTimeout(function() {
        App.FormularSheet.refresh(root);
      }, 0);
    },

    refresh: function(root) {
      var sheet = App.FormularSheet;
      var texts = sheet.texts(root);
      var items = $(root).find(".js-formular-item");
      var entries = [];
      var done, failed, invalid, complete, numbers, note;

      if (!items.length) {
        return;
      }

      items.each(function() {
        var state = sheet.state(root, this.getAttribute("data-formular-item"));

        entries.push({
          key: this.getAttribute("data-formular-item"),
          name: this.getAttribute("data-formular-name"),
          target: this.getAttribute("data-formular-target"),
          state: state
        });

        this.classList.toggle("dt-done", state === "done");
        this.classList.toggle("dt-open", state === "open");
        this.classList.toggle("dt-error", state === "error");
        $(this).find(".js-formular-item-state").text(texts[state + "_state"] || "");
      });

      done = entries.filter(function(entry) { return entry.state === "done"; }).length;
      failed = entries.filter(function(entry) { return entry.state === "error"; }).length;
      invalid = $(root).find(".formular-field.-invalid").length;
      complete = done === entries.length;
      numbers = { done: done, total: entries.length };

      $(root).find(".js-formular-count").text(sheet.fill(texts.count, numbers));

      $(root).find(".js-formular-progress").each(function() {
        this.setAttribute("aria-valuenow", done);
        this.setAttribute("aria-label", sheet.fill(texts.progress_label, numbers));
        this.firstElementChild.style.width = Math.round(done / entries.length * 100) + "%";
      });

      $(root).find(".js-formular-checklist, .js-formular-checklist-short").each(function() {
        this.classList.toggle("dt-complete", complete);
        this.classList.toggle("dt-has-errors", invalid > 0);
      });

      if (invalid === 1) {
        note = texts.note_errors_one;
      } else if (invalid > 1) {
        note = sheet.fill(texts.note_errors_other, { count: invalid });
      } else {
        note = complete ? texts.note_complete : texts.note_open;
      }

      sheet.setText($(root).find(".js-formular-note"), note);
      sheet.refreshShort(root, texts, entries, complete, invalid);
    },

    // A text that did not change is left alone, so a screen reader hears it only once.
    setText: function(nodes, text) {
      nodes.each(function() {
        if ($.trim(this.textContent) !== text) {
          this.textContent = text;
        }
      });
    },

    refreshShort: function(root, texts, entries, complete, invalid) {
      var short = $(root).find(".js-formular-checklist-short")[0];
      var heading, chips, wanted, current;

      if (!short) {
        return;
      }

      heading = invalid > 0 ? texts.short_errors : (complete ? texts.note_complete : texts.short_open);
      chips = short.querySelector(".js-formular-chips");
      wanted = entries.filter(function(entry) { return entry.state !== "done"; });
      current = Array.prototype.map.call(chips.children, function(chip) {
        return chip.getAttribute("data-formular-item") + ":" + chip.className;
      });

      App.FormularSheet.setText($(short).find(".js-formular-short-title"), heading);
      short.setAttribute("aria-label", heading);

      if (current.join("|") === wanted.map(function(entry) {
        return entry.key + ":" + (entry.state === "error" ? "dt-error" : "dt-open");
      }).join("|")) {
        return;
      }

      chips.innerHTML = "";

      wanted.forEach(function(entry) {
        var chip = document.createElement("li");
        var link = document.createElement("a");

        chip.setAttribute("data-formular-item", entry.key);
        chip.className = entry.state === "error" ? "dt-error" : "dt-open";
        link.className = "dt-checklist-chip js-formular-jump";
        link.href = "#" + entry.target;
        link.textContent = entry.name;
        chip.appendChild(link);
        chips.appendChild(chip);
      });
    },

    onEdit: function(root, target) {
      var block = $(target).closest(".formular-field")[0];

      if (block) {
        App.FormularSheet.clearError(root, block);
      }

      App.FormularSheet.refresh(root);
    },

    // The entry was changed: what the server said about it no longer holds.
    clearError: function(root, block) {
      var key = block.getAttribute("data-formular-field");
      var summary = $(root).find(".js-formular-errors");
      var errorId = $(block).find(".js-formular-error-text").attr("id");

      if (!block.classList.contains("-invalid")) {
        return;
      }

      block.classList.remove("-invalid");
      $(block).find(".js-formular-error-text").remove();
      $(block).find("[aria-invalid]").removeAttr("aria-invalid");

      $(block).find("[aria-describedby]").each(function() {
        var ids = (this.getAttribute("aria-describedby") || "").split(/\s+/).filter(function(id) {
          return id && id !== errorId;
        });

        if (ids.length) {
          this.setAttribute("aria-describedby", ids.join(" "));
        } else {
          this.removeAttribute("aria-describedby");
        }
      });

      summary.find("li").filter(function() {
        return this.getAttribute("data-formular-error") === key;
      }).remove();

      App.FormularSheet.retitle(root, summary);
    },

    // The summary counts what is left; with nothing left it goes.
    retitle: function(root, summary) {
      var texts = App.FormularSheet.texts(root);
      var left = summary.find("li").length;

      if (!left) {
        summary.remove();
        return;
      }

      summary.find(".formular-errors--title").text(
        left === 1 ? texts.errors_title_one : App.FormularSheet.fill(texts.errors_title_other, { count: left })
      );
    },

    onJump: function(event, link) {
      var target = document.getElementById((link.getAttribute("href") || "").replace(/^#/, ""));
      var control;

      if (!target) {
        return;
      }

      event.preventDefault();

      control = $(target).find(
        "[data-formular-input], .js-formular-upload-add, .formular-upload-row--title input, .formular-upload-row label"
      ).filter(":visible").first()[0];

      target.scrollIntoView({ block: "start" });

      if (control) {
        if (control.tagName === "LABEL") {
          control = document.getElementById(control.getAttribute("for")) || control;
        }

        control.focus({ preventScroll: true });
      }
    },

    widget: function(input) {
      return $(input).data("blueimpFileupload") || $(input).data("blueimp-fileupload");
    },

    // A row was added to an upload field: the upload is switched on where the page has not
    // done it (a phase loaded later), and the file window opens right away.
    onRowAdded: function(root, row) {
      var sheet = App.FormularSheet;
      var input = $(row).find("input[type='file']")[0];

      if (!input) {
        return;
      }

      if (!sheet.widget(input)) {
        if (input.classList.contains("js-image-attachment")) {
          App.Imageable.initializeDirectUploadInput(input);
        } else {
          App.Documentable.initializeDirectUploadInput(input);
        }
      }

      // Whoever closes the file window without a file gets the empty field back.
      input.addEventListener("cancel", function() {
        var line = $(input).closest(".formular-upload-row");
        var upload = line.closest(".js-formular-upload");

        if (!line.length || sheet.stored(line[0]) || $.trim(line.find("p.file-name").text()) !== "") {
          return;
        }

        line.find(".action-remove a").trigger("click");
        sheet.onRemove(root, upload[0]);
      });

      input.click();
      sheet.later(root);
    },

    // A file was taken away: the card counts again, and the focus, which went with the row,
    // lands on the empty upload field.
    onRemove: function(root, upload) {
      window.setTimeout(function() {
        var add = upload ? upload.querySelector(".js-formular-upload-add") : null;
        var active = document.activeElement;

        App.FormularSheet.refresh(root);

        if (add && $(add).is(":visible") && (!active || active === document.body)) {
          add.focus({ preventScroll: true });
        }
      }, 60);
    },

    // In a phase that was loaded later nobody else takes an uploaded file out of the page.
    onCachedRemoved: function(event, link) {
      event.preventDefault();
      $(link).closest(".direct-upload").remove();
    },

    onUploaded: function(root, input, success) {
      window.setTimeout(function() {
        var row = $(input).closest(".formular-upload-row")[0];
        var active = document.activeElement;
        var next;

        App.FormularSheet.refresh(root);
        App.FormularSheet.nameRemoveLink(root, row);

        if (!row || (active && active !== document.body && !row.contains(active))) {
          return;
        }

        next = success ? $(row).find(".formular-upload-row--title input")[0] : input;

        if (next) {
          next.focus({ preventScroll: true });
        }
      }, 0);
    },

    // The link the server sends for an uploaded file calls every file a document; a picture
    // gets its own name back.
    nameRemoveLink: function(root, row) {
      var texts = App.FormularSheet.texts(root);
      var name = row && row.classList.contains("-image") ? texts.remove_image : null;

      if (name) {
        $(row).find(".action-remove a").attr({ title: name, "aria-label": name });
      }
    },

    // The server sent the form back with errors: the summary takes the focus.
    afterErrors: function() {
      var root = $("#formular " + App.FormularSheet.ROOT)[0];
      var summary = root && root.querySelector(".js-formular-errors");

      if (!summary) {
        return;
      }

      summary.scrollIntoView({ block: "start" });
      summary.focus({ preventScroll: true });
    },

    // The form was sent: the thanks take the focus.
    afterDone: function() {
      var title = document.querySelector("#formular .js-formular-done-title");

      if (!title) {
        return;
      }

      title.scrollIntoView({ block: "center" });
      title.focus({ preventScroll: true });
    }
  };

  App.FormularSheet.bind();
}).call(this);
