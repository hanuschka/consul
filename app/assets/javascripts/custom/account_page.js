// "Mein Konto" answers what the citizen does: a switch says that it has saved (and jumps
// back where it could not), a marked notification leaves its list and the numbers follow
// (the views, the head of the account, the picture in the header), a picture that is being
// uploaded shows it and says at its own button that it is saved. Unread and read change in
// place, where the citizen stands. Everything is also said to a screen reader in .js-account-live.
(function() {
  "use strict";

  const STATUS_MS = 2500;
  const AFTER_SHARED_SWITCH_MS = 40;

  App.AccountPage = {
    initialize() {
      // Bound to the document, so once is enough for every later page.
      if (this.bound) return;
      this.bound = true;

      const $document = $(document);
      const switchForm = ".js-account-switch .js-livesubmit-checkbox";
      const markForm = ".js-account-notification-mark";
      const headForm = ".js-account-head form[data-remote]";
      const view = ".js-account-notifications .js-account-notifications-view";

      $document.on("ajax:error", switchForm, (event) => { event.currentTarget.dataset.accountFailed = "true"; });
      $document.on("ajax:complete", switchForm, (event) => this.switchAnswered(event.currentTarget));

      $document.on("ajax:success", markForm, (event) => this.notificationMarked(event.currentTarget));
      $document.on("ajax:error", markForm, (event) => {
        this.announce(event.currentTarget.closest(".js-account-notifications").dataset.failedText);
      });

      $document.on("click", view, (event) => this.showView(event));

      $document.on("ajax:send", headForm, () => this.setBusy(".users-profile-banner--avatar-edit-button", true));
      $document.on("ajax:complete", headForm, () => this.setBusy(".users-profile-banner--avatar-edit-button", false));
      $document.on("ajax:error", headForm, () => this.uploadFailed());

      // The pictures of the head do not go through a remote form all the way: the title
      // picture is sent as FormData, the profile picture is uploaded before its form is sent.
      $document.ajaxSend((_event, _xhr, settings) => this.setBusy(this.uploadButton(settings), true));
      $document.ajaxComplete((_event, _xhr, settings) => this.setBusy(this.uploadButton(settings), false));
      $document.ajaxError((_event, _xhr, settings) => {
        if (this.uploadButton(settings)) this.uploadFailed();
      });
    },

    // ---------- Switches ----------

    // The shared script of the switch (livesubmit_checkbox.js) turns it after every answer,
    // also after a failed one. Here it is turned back and says so.
    switchAnswered(form) {
      const failed = form.dataset.accountFailed === "true";
      delete form.dataset.accountFailed;

      setTimeout(() => {
        if (failed) this.turnSwitch(form);
        this.showSwitchStatus(form, !failed);
      }, AFTER_SHARED_SWITCH_MS);
    },

    turnSwitch(form) {
      const value = form.querySelector(".js-livesubmit-checkbox-value");
      const button = form.querySelector('button[type="submit"]');

      if (value.value === "true") {
        value.value = "false";
        button.setAttribute("aria-pressed", "true");
        button.innerHTML = form.dataset.enabledText;
      } else {
        value.value = "true";
        button.setAttribute("aria-pressed", "false");
        button.innerHTML = form.dataset.disabledText;
      }
    },

    showSwitchStatus(form, saved) {
      const row = form.closest(".js-account-switch");
      const status = row.querySelector(".js-account-switch-status");
      const texts = row.closest(".js-account-switches").dataset;
      const text = saved ? texts.savedText : texts.failedText;
      const icon = document.createElement("i");

      icon.className = saved ? "fas fa-check" : "fas fa-exclamation-circle";
      icon.setAttribute("aria-hidden", "true");

      status.textContent = "";
      status.append(icon, " " + text);
      status.classList.toggle("-failed", !saved);
      status.hidden = false;

      clearTimeout(status.accountTimer);
      if (saved) {
        status.accountTimer = setTimeout(() => { status.hidden = true; }, STATUS_MS);
      }

      this.announce(row.querySelector(".account-switch--label").textContent.trim() + ": " + text);
    },

    // ---------- Notifications ----------

    notificationMarked(form) {
      const row = form.closest(".js-account-notification");
      const section = row.closest(".js-account-notifications");
      const list = row.parentElement;
      const nowRead = form.dataset.marks === "read";
      const neighbour = row.nextElementSibling || row.previousElementSibling;
      const hadFocus = row.contains(document.activeElement);

      row.remove();

      section.dataset.unread = Math.max(0, Number(section.dataset.unread) + (nowRead ? -1 : 1));
      section.dataset.read = Math.max(0, Number(section.dataset.read) + (nowRead ? 1 : -1));
      this.showCounts(Number(section.dataset.unread), Number(section.dataset.read));

      if (!list.children.length) {
        list.hidden = true;
        section.querySelector(".js-account-empty").hidden = false;
      }

      // The button is gone with its row: the focus goes on to the next row, else to the views.
      if (hadFocus) {
        const target = neighbour ? neighbour.querySelector("button") : section.querySelector("[aria-current]");
        if (target) target.focus();
      }

      this.announce(nowRead ? section.dataset.markedReadText : section.dataset.markedUnreadText);
    },

    // The other view is fetched and put in place of the card: the page keeps its place and
    // the address says which view it is (a reload shows the same), without a new history entry.
    // A click with a modifier opens the link as usual, a failed fetch loads the page.
    showView(event) {
      const link = event.currentTarget;
      const section = link.closest(".js-account-notifications");

      if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      if (link.getAttribute("aria-current") === "true" || section.getAttribute("aria-busy") === "true") return;

      const address = link.pathname + link.search;
      section.setAttribute("aria-busy", "true");

      fetch(address, { credentials: "same-origin", headers: { Accept: "text/html" } })
        .then((response) => {
          if (!response.ok) throw new Error(response.status);
          return response.text();
        })
        .then((html) => {
          const fresh = new DOMParser().parseFromString(html, "text/html").getElementById(section.id);
          if (!fresh) throw new Error("no notifications");

          section.replaceWith(fresh);
          history.replaceState(history.state, "", address);

          const current = fresh.querySelector(".js-account-notifications-view[aria-current]");
          if (current) current.focus({ preventScroll: true });

          this.showCounts(Number(fresh.dataset.unread), Number(fresh.dataset.read));
        })
        .catch(() => { window.location.href = link.href; });
    },

    showCounts(unread, read) {
      document.querySelectorAll(".js-account-unread-number").forEach((number) => {
        const chip = number.closest("[data-hide-zero]");

        number.textContent = unread;
        if (chip) chip.hidden = unread === 0;
      });

      document.querySelectorAll(".js-account-read-number").forEach((number) => {
        number.textContent = read;
      });

      document.querySelectorAll(".js-account-mark-all").forEach((form) => {
        form.hidden = unread === 0;
      });

      this.showHeaderCount(unread);
    },

    // The number at the picture in the header is only there while something is unread.
    showHeaderCount(unread) {
      const link = document.querySelector(".main-navigation-item-user-account");
      if (!link) return;

      let count = link.querySelector(".user-notification--count");

      if (unread === 0) {
        if (count) count.remove();
        return;
      }

      if (!count) {
        count = document.createElement("span");
        count.className = "user-notification--count";
        link.append(count);
      }

      count.textContent = unread;
    },

    // ---------- Pictures of the head ----------

    // A new profile picture is the picture in the header too (it stood there as a picture
    // or as the first letter of the name).
    showHeaderPicture(html) {
      document.querySelectorAll(".main-navigation-item--account--image-wrapper").forEach((wrapper) => {
        wrapper.innerHTML = html;
      });
    },

    uploadButton(settings) {
      if (!document.querySelector(".js-account-head") || !(settings.data instanceof FormData)) return null;

      if (settings.data.has("account[background_image]")) return ".users-profile-banner--band-button";
      if (settings.data.has("attachment")) return ".users-profile-banner--avatar-edit-button";

      return null;
    },

    setBusy(selector, busy) {
      const button = selector && document.querySelector(".js-account-head " + selector);
      if (!button) return;

      button.classList.toggle("-busy", busy);
      button.setAttribute("aria-busy", busy ? "true" : "false");
      button.querySelector("i").className = busy ? "fas fa-spinner fa-spin" : this.restingIcon(button);

      if (busy) this.announce(document.querySelector(".js-account-head").dataset.uploadingText);
    },

    restingIcon(button) {
      return button.classList.contains("-saved") ? "fas fa-check" : "fas fa-camera";
    },

    // A saved picture answers where it was changed: its button shows a tick for a moment (the
    // title picture with the word), then the camera again. Nothing covers the head.
    pictureSaved(kind, text) {
      const head = document.querySelector(".js-account-head");
      const button = head && head.querySelector(kind === "background" ?
        ".users-profile-banner--band-button" : ".users-profile-banner--avatar-edit-button");

      this.announce(text);
      if (!button) return;

      const label = button.querySelector("span");

      if (label && !button.dataset.accountLabel) button.dataset.accountLabel = label.textContent;
      if (label) label.textContent = head.dataset.savedText;
      button.classList.add("-saved");
      button.querySelector("i").className = this.restingIcon(button);

      clearTimeout(button.accountTimer);
      button.accountTimer = setTimeout(() => {
        button.classList.remove("-saved");
        if (label) label.textContent = button.dataset.accountLabel;
        if (!button.classList.contains("-busy")) button.querySelector("i").className = this.restingIcon(button);
      }, STATUS_MS);
    },

    uploadFailed() {
      const template = document.querySelector(".js-account-upload-failed");

      if (template) App.FlashMessages.showFromTemplate(template);
    },

    // ---------- Said to a screen reader ----------

    announce(text) {
      const region = document.querySelector(".js-account-live");
      if (!region || !text) return;

      region.textContent = "";
      setTimeout(() => { region.textContent = text; }, 60);
    }
  };
}).call(this);
