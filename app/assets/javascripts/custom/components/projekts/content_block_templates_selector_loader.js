(function() {
  "use strict";

  const REQUEST_TIMEOUT_MS = 15000;
  const PREFETCH_TIMEOUT_MS = 2000;
  // Width a template preview is laid out at before it is scaled to its tile.
  const PREVIEW_WIDTH = 900;
  const RAIL_KEYS = ["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Home", "End"];

  App.ContentBlockTemplatesSelector = {
    requests: {},
    activeSection: null,
    lastRequestedSection: null,
    loadedPreviewIframes: new Set(),
    boundDialogClose: null,
    resizeObserver: null,
    savedListsObserver: null,
    documentBound: false,

    initialize() {
      if (!this.documentBound) {
        $(document).on("click", ".js-content-block-templates-retry", this.handleRetry.bind(this));
        $(document).on("keydown", ".js-content-block-templates-rail .js-tab", this.handleRailKeydown.bind(this));
        this.documentBound = true;
      }

      // "close" does not bubble, so the dialog's close is caught while it
      // captures; the stored handler keeps re-initialization from stacking.
      this.boundDialogClose = this.boundDialogClose || this.handleDialogClose.bind(this);
      document.addEventListener("close", this.boundDialogClose, true);

      this.observeSize();
      this.schedulePrefetch();
    },

    // The tiles change width with the dialog, so the scale of the previews
    // follows the container rather than the window.
    observeSize() {
      const container = this.getContainer()[0];

      if (!container || !window.ResizeObserver) return

      if (this.resizeObserver) this.resizeObserver.disconnect();

      this.resizeObserver = new ResizeObserver(() => this.fitPreviews());
      this.resizeObserver.observe(container);
    },

    // One zoom for the whole dialog: every tile of a panel has the same width.
    fitPreviews() {
      const container = this.getContainer()[0];

      if (!container) return

      const frame = container.querySelector(".shared-tabs-panel.is-active .custom-content-template--frame");

      if (!frame || frame.clientWidth === 0) return

      const dialog = container.closest("dialog") || container;
      dialog.style.setProperty("--tpl-zoom", String(frame.clientWidth / PREVIEW_WIDTH));
    },

    // Arrow keys move through the rail and switch the panel with the focus,
    // as a vertical tab list does; only the active tab is in the tab order.
    handleRailKeydown(event) {
      if (!RAIL_KEYS.includes(event.key)) return

      const tabs = Array.from(event.currentTarget.closest(".js-tabs").querySelectorAll(".js-tab"));
      const index = tabs.indexOf(event.currentTarget);
      let next = index;

      if (event.key === "Home") next = 0;
      else if (event.key === "End") next = tabs.length - 1;
      else if (event.key === "ArrowUp" || event.key === "ArrowLeft") next = (index - 1 + tabs.length) % tabs.length;
      else next = (index + 1) % tabs.length;

      event.preventDefault();
      tabs[next].focus();
      tabs[next].click();
    },

    syncRailTabindex($container) {
      $container.find(".js-content-block-templates-rail .js-tab").each(function() {
        this.setAttribute("tabindex", this.getAttribute("aria-selected") === "true" ? "0" : "-1");
      });
    },

    // Creating or deleting a saved block changes its list in place; the
    // count beside the rail entry follows the list.
    observeSavedLists($container) {
      if (this.savedListsObserver) this.savedListsObserver.disconnect();

      if (!window.MutationObserver) return

      this.savedListsObserver = new MutationObserver((records) => {
        records.forEach((record) => this.updateSavedCount(record.target));
      });

      $container.find(".js-saved-content-blocks-list").each((_index, list) => {
        this.savedListsObserver.observe(list, { childList: true });
      });
    },

    updateSavedCount(list) {
      const panel = list.closest(".shared-tabs-panel");

      if (!panel) return

      const tab = document.querySelector(`.js-tab[href="#${panel.id}"]`);
      const countElement = tab && tab.querySelector(".custom-content-block-templates-selector--tab-count");

      if (!countElement) return

      countElement.textContent = list.querySelectorAll(".js-saved-content-block-item").length;
    },

    handleDialogClose(event) {
      if (!event.target.contains(this.getContainer()[0])) return

      this.unloadPreviewIframes(null);
    },

    getContainer() {
      return $(".js-content-block-templates-selector--inner");
    },

    getErrorElement() {
      return $(".js-content-block-templates-error");
    },

    handleRetry() {
      this.loadTemplatesContent(this.lastRequestedSection);
    },

    // The templates are ~320KB of live previews, too much to put in every page
    // an admin loads. Warming the default section once the page is idle keeps
    // that weight out of the document while still opening the dialog instantly.
    //
    // The selector shell sits in the global layout, so the trigger button is
    // what tells us this page can actually open it — without that check every
    // admin page view would fetch templates it will never show.
    schedulePrefetch() {
      if (document.querySelector(".js-show-content-block-templates") === null) return

      const warm = () => this.requestTemplates(this.defaultSection());

      if (window.requestIdleCallback) {
        window.requestIdleCallback(warm, { timeout: PREFETCH_TIMEOUT_MS });
        return
      }

      setTimeout(warm, PREFETCH_TIMEOUT_MS);
    },

    defaultSection() {
      const contentBlocksList = document.querySelector(".js-content-blocks-list");

      if (contentBlocksList && contentBlocksList.dataset.templateSection) {
        return contentBlocksList.dataset.templateSection
      }

      return "projekt_page"
    },

    // One in-flight request per section, reused as the cache once it resolves.
    // A rejected request is dropped so the retry button issues a fresh one.
    requestTemplates(section) {
      const cacheKey = section || "default";

      if (this.requests[cacheKey]) return this.requests[cacheKey]

      const ajaxData = {};

      if (section) {
        ajaxData.section = section;
      }

      const request = $.ajax({
        url: "/projekt_content_block_templates",
        method: "GET",
        dataType: "html",
        data: ajaxData,
        timeout: REQUEST_TIMEOUT_MS
      });

      request.fail(() => delete this.requests[cacheKey]);

      this.requests[cacheKey] = request;

      return request
    },

    isReady(cacheKey) {
      return Boolean(this.requests[cacheKey] && this.requests[cacheKey].state() === "resolved")
    },

    loadTemplatesContent(section) {
      const cacheKey = section || "default";

      this.lastRequestedSection = section;

      if (this.activeSection === cacheKey) {
        this.hydrateActivePanel(this.getContainer());
        return
      }

      if (!this.isReady(cacheKey)) {
        this.showSpinner();
      }

      this.requestTemplates(section)
        .then((html) => this.renderTemplates(html, cacheKey))
        .catch(() => this.handleLoadError());
    },

    renderTemplates(html, cacheKey) {
      this.hideSpinner();

      const $container = this.getContainer();
      this.loadedPreviewIframes.clear();
      $container.html(html).show();

      this.reinitContentComponents($container);

      this.activeSection = cacheKey;

      this.hydrateActivePanel($container);
    },

    reinitContentComponents($container) {
      this.storeOrbitHeights($container);
      App.Studio.ContentBlocks.DomHelpers.reinitFoundationWidgets(document);
      this.restoreOrbitHeights($container);

      $container.find('.js-tabs').on('tabs:changed', () => this.handleTabsChanged($container));
      this.observeSavedLists($container);
    },

    handleTabsChanged($container) {
      this.syncRailTabindex($container);
      this.restoreOrbitHeights($container);
      this.hydrateActivePanel($container);
    },

    // Map templates mark their map region with a {{projekt_map}} placeholder.
    // Hydrate only the visible (active) tab panel so Leaflet initializes at the
    // real container size — a map built inside a hidden panel renders at 0x0.
    // Idempotent: embeds already hydrated (token gone) are skipped.
    // Preview iframes (videos, external pages) arrive with their src held
    // back for the same reason: only the shown panel should load them.
    hydrateActivePanel($container) {
      const activePanel = $container.find(".shared-tabs-panel.is-active")[0];

      if (!activePanel) return

      this.fitPreviews();
      App.Studio.ContentBlocks.MapEmbed.hydrateIn(activePanel);
      this.unloadPreviewIframes(activePanel);
      this.loadPreviewIframes(activePanel);
    },

    loadPreviewIframes(panel) {
      panel
        .querySelectorAll(".js-template-preview-iframe")
        .forEach((iframe) => this.loadPreviewIframe(iframe));
    },

    // Restores the template's own markup, since inserting or copying a
    // template reads the preview's HTML.
    loadPreviewIframe(iframe) {
      iframe.src = iframe.dataset.previewSrc;
      iframe.removeAttribute("data-preview-src");
      iframe.removeAttribute("class");
      this.loadedPreviewIframes.add(iframe);
    },

    // A started video keeps playing in a hidden panel or a closed dialog, so
    // every loaded iframe outside the kept panel goes back to being held.
    unloadPreviewIframes(keptPanel) {
      this.loadedPreviewIframes.forEach((iframe) => {
        if (keptPanel && keptPanel.contains(iframe)) return

        this.unloadPreviewIframe(iframe);
      });
    },

    unloadPreviewIframe(iframe) {
      iframe.dataset.previewSrc = iframe.getAttribute("src");
      iframe.removeAttribute("src");
      iframe.className = "js-template-preview-iframe";
      this.loadedPreviewIframes.delete(iframe);
    },

    storeOrbitHeights($container) {
      $container.find(".orbit-container[style*='height']").each(function() {
        const height = $(this).css("height");
        $(this).attr("data-height", height);
      });
    },

    restoreOrbitHeights($container) {
      setTimeout(() => {
        $container.find(".orbit-container[data-height]").css("height", function() {
          return $(this).attr("data-height");
        });
      }, 50);
    },

    showSpinner() {
      this.getErrorElement().hide();
      $(".js-content-block-templates-spinner").show();
      this.getContainer().hide();
    },

    hideSpinner() {
      $(".js-content-block-templates-spinner").hide();
    },

    handleLoadError() {
      this.hideSpinner();

      this.getContainer().hide();
      this.getErrorElement().show();
    }
  };
}).call(this);
