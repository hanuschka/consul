(function() {
  "use strict";

  // The EU AI Act notice stays up well past what a slow reader needs, then
  // yields the space once the conversation is under way.
  const NOTICE_VISIBLE_MS = 10000;

  // One conversation at a time: deactivateAll closes any other widget before a
  // new one opens, so a single session and a single notice timer are enough.
  App.VoiceAssistantWidget = {
    session: null,
    sessionWidget: null,
    noticeTimer: null,
    defaultWaveColor: "#97d8ff",

    initialize() {
      const $document = $(document);

      this.destroy();

      if (!document.querySelector(".js-va-widget")) { return; }

      $document.on("click.vaWidget", ".js-va-toggle", this.handleToggle.bind(this));
      $document.on("click.vaWidget", ".js-va-start", this.handleStart.bind(this));
      $document.on("click.vaWidget", ".js-va-mute", this.handleMute.bind(this));
      $document.on("click.vaWidget", ".js-va-close", this.handleClose.bind(this));
    },

    destroy() {
      $(document).off(".vaWidget");

      if (this.session) {
        this.session.stop();
      }

      if (this.noticeTimer) {
        clearTimeout(this.noticeTimer);
      }

      this.session = null;
      this.sessionWidget = null;
      this.noticeTimer = null;
    },

    handleToggle(event) {
      const widget = event.currentTarget.closest(".js-va-widget");

      if (!widget) { return; }

      this.deactivateAll(widget);
      widget.classList.add("-active");
      widget.dataset.state = "active";

      this.startSession(widget);
    },

    handleStart(event) {
      const widget = event.currentTarget.closest(".js-va-widget");

      if (!widget) { return; }

      this.startSession(widget);
    },

    handleMute(event) {
      const widget = event.currentTarget.closest(".js-va-widget");

      if (!widget) { return; }
      if (this.sessionWidget !== widget) { return; }

      this.session.pauseToggle();
    },

    handleClose(event) {
      const widget = event.currentTarget.closest(".js-va-widget");

      this.deactivate(widget);
    },

    startSession(widget) {
      if (this.sessionWidget === widget) { return; }
      if (typeof App.VoiceAssistantSession === "undefined") { return; }

      const container = widget.closest(".js-va-container");
      const config = container ? container.dataset : {};

      if (App.AssistantUserResourceForm && container) {
        App.AssistantUserResourceForm.initialize(container);
      }

      this.hideFailure(widget);

      const session = new App.VoiceAssistantSession({
        widget: widget,
        vizContainer: widget.querySelector(".js-va-viz"),
        waveColor: this.getWaveColor(widget),
        createSessionUrl: config.createSessionUrl,
        codename: config.codename,
        projektPhaseId: config.projektPhaseId,
        connectTimeoutMs: Number(config.connectTimeoutMs),
        onStatusChange: (status) => this.handleSessionStatusChange(session, widget, status),
        onFailure: (failure) => this.showFailure(widget, failure)
      });
      this.session = session;
      this.sessionWidget = widget;

      session.start();
    },

    // A session the widget has let go of (closed or replaced) still finishes its
    // own teardown; its late status changes must not touch the widget or forget
    // the session that replaced it.
    handleSessionStatusChange(session, widget, status) {
      if (this.session !== session) return;

      this.handleStatusChange(widget, status);
    },

    forgetSession(widget) {
      if (this.sessionWidget !== widget) { return; }

      this.session = null;
      this.sessionWidget = null;
    },

    handleStatusChange(widget, status) {
      widget.dataset.state = status;

      const live = status === "starting" || status === "running" || status === "paused";

      widget.classList.toggle("-va-live", live);
      widget.classList.toggle("-va-starting", status === "starting");
      widget.classList.toggle("-listening", status === "running");
      widget.classList.toggle("-va-muted", status === "paused");

      this.updateMuteTooltip(widget, status === "paused" ? "unmute" : "mute");

      if (status === "running") {
        widget.classList.add("-va-notice-shown");
        this.scheduleNoticeHide(widget);
      }

      if (status === "initialized") {
        this.forgetSession(widget);
      }
    },

    scheduleNoticeHide(widget) {
      if (widget.classList.contains("-va-notice-hidden")) { return; }
      if (this.noticeTimer) { return; }

      this.noticeTimer = setTimeout(() => {
        widget.classList.add("-va-notice-hidden");
        this.noticeTimer = null;
      }, NOTICE_VISIBLE_MS);
    },

    resetNotice(widget) {
      if (this.noticeTimer) {
        clearTimeout(this.noticeTimer);
        this.noticeTimer = null;
      }

      widget.classList.remove("-va-notice-shown");
      widget.classList.remove("-va-notice-hidden");
    },

    // The message takes the place of the wave, beside the start button, and is
    // announced through its live region.
    showFailure(widget, failure) {
      const failureMessage = this.getFailureMessage(widget);

      failureMessage.textContent = failureMessage.dataset[`${failure}Message`];
      widget.classList.add("-va-failed");

      // The control that started the attempt is hidden while connecting, so
      // keyboard focus fell back to the page or sits on a hidden button: hand it
      // to the start button. Focus the citizen moved into the form stays put.
      const focusedElement = document.activeElement;

      if (focusedElement === document.body || widget.contains(focusedElement)) {
        widget.querySelector(".js-va-start").focus();
      }
    },

    hideFailure(widget) {
      widget.classList.remove("-va-failed");
      this.getFailureMessage(widget).textContent = "";
    },

    getFailureMessage(widget) {
      return widget.querySelector(".js-va-failure");
    },

    updateMuteTooltip(widget, kind) {
      const muteButton = widget.querySelector(".js-va-mute");

      if (!muteButton) { return; }

      const text = kind === "unmute" ? muteButton.dataset.unmuteText : muteButton.dataset.muteText;
      muteButton.setAttribute("aria-label", text);

      const tip = widget.querySelector(".voice-assistant-widget--mute-tip");

      if (!tip) { return; }

      const body = tip.querySelector(".rich-tooltip--body");

      if (body) {
        body.textContent = text;
      }
    },

    deactivate(widget) {
      if (!widget) { return; }

      if (this.sessionWidget === widget) {
        this.session.stop();
        this.forgetSession(widget);
      }

      widget.classList.remove("-active");
      widget.classList.remove("-listening");
      widget.classList.remove("-va-muted");
      widget.classList.remove("-va-live");
      widget.classList.remove("-va-starting");
      widget.dataset.state = "idle";

      this.hideFailure(widget);
      this.resetNotice(widget);
    },

    deactivateAll(except) {
      const widgets = document.querySelectorAll(".js-va-widget");

      widgets.forEach((widget) => {
        if (widget !== except) {
          this.deactivate(widget);
        }
      });
    },

    getWaveColor(widget) {
      const color = getComputedStyle(widget).getPropertyValue("--va-wave-color").trim();

      return color || this.defaultWaveColor;
    }
  };
}).call(this);
