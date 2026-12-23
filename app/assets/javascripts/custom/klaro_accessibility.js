(function() {
  "use strict";

  App.KlaroAccessibility = {
    isModalActive: false,
    klaroElement: null,
    observer: null,
    bodyObserver: null,
    keyHandlerBound: false,

    initialize: function() {
      this.disconnectObservers();

      this.isModalActive = false;

      this.klaroElement = document.getElementById('klaro');

      if (this.klaroElement) {
        this.startObserving();
      } else {
        this.waitForKlaro();
      }
    },

    disconnectObservers: function() {
      if (this.observer) {
        this.observer.disconnect();
        this.observer = null;
      }

      if (this.bodyObserver) {
        this.bodyObserver.disconnect();
        this.bodyObserver = null;
      }
    },

    waitForKlaro: function() {
      this.bodyObserver = new MutationObserver(() => {
        this.klaroElement = document.getElementById('klaro');

        if (this.klaroElement) {
          this.bodyObserver.disconnect();
          this.bodyObserver = null;
          this.startObserving();
        }
      });

      this.bodyObserver.observe(document.body, { childList: true });
    },

    startObserving: function() {
      this.observer = new MutationObserver(() => {
        this.checkModalState();
      });

      this.observer.observe(this.klaroElement, { childList: true, subtree: true });
      this.checkModalState();
      this.bindKeyHandler();
    },

    getModalContainer: function() {
      if (!this.klaroElement) return null;

      var candidates = this.klaroElement.querySelectorAll('.cookie-modal, .cookie-modal-notice');

      // Not offsetParent: it is null for every fixed element, and the window of Klaro is one.
      for (var i = 0; i < candidates.length; i++) {
        if (candidates[i].getClientRects().length > 0) return candidates[i];
      }

      return null;
    },

    updateNoticeSpacing: function() {
      if (!this.klaroElement) return;

      // The room the notice takes at the lower edge, with the gap below a floating card.
      // The browser keeps a focused element above the notice when it scrolls to it.
      // In a low window the notice stands in the page (cookie_banner.scss) and needs no room.
      var notice = this.klaroElement.querySelector('.cookie-notice:not(.cookie-notice-hidden)');
      var noticeStyle = notice ? window.getComputedStyle(notice) : null;
      var floating = noticeStyle && noticeStyle.position === 'fixed';
      var room = floating ? notice.offsetHeight + (parseFloat(noticeStyle.bottom) || 0) : 0;

      document.documentElement.style.scrollPaddingBottom = room ? room + 'px' : '';

      // Only the old banner across the full width gets extra room below the page, so that
      // the footer can be reached. Under the card of the new design (cookie_banner.scss)
      // that room would be an empty strip below the footer; the card carries the links to
      // privacy policy and imprint itself.
      if (App.KlaroBanner && App.KlaroBanner.active(this.klaroElement)) return;

      document.body.style.paddingBottom = room ? room + 'px' : '';
    },

    checkModalState: function() {
      if (App.KlaroBanner) App.KlaroBanner.decorate(this.klaroElement);

      this.updateNoticeSpacing();

      var modal = this.getModalContainer();
      var isVisible = !!modal;

      if (isVisible && !this.isModalActive) {
        this.activateTrap(modal);
      } else if (!isVisible && this.isModalActive) {
        this.deactivateTrap();
      }
    },

    activateTrap: function(modal) {
      this.isModalActive = true;

      var dialogEl = modal.querySelector('.cm-modal') || modal;
      dialogEl.setAttribute('role', 'dialog');
      dialogEl.setAttribute('aria-modal', 'true');

      App.FocusTrap.setBackgroundInert([this.klaroElement], modal);

      setTimeout(() => {
        var focusable = App.FocusTrap.getFocusableElements(modal);

        if (focusable.length > 0) {
          focusable[0].focus();
        }
      }, 50);
    },

    deactivateTrap: function() {
      this.isModalActive = false;
      App.FocusTrap.removeBackgroundInert();
    },

    bindKeyHandler: function() {
      if (this.keyHandlerBound) return;

      this.keyHandlerBound = true;

      window.addEventListener('resize', () => {
        this.updateNoticeSpacing();
      });

      document.addEventListener('keydown', (event) => {
        if (!this.isModalActive) return;
        if (event.key !== 'Tab' && event.which !== 9) return;

        var modal = this.getModalContainer();
        if (!modal) return;

        App.FocusTrap.handleTabKey(event, modal);
      });
    }
  };
}).call(this);
