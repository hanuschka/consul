(function() {
  "use strict";
  App.Studio.PreviewMode = {
    initialize() {
      // Window-level flag: the admin topbar (and this module's button) exists
      // on non-projekt pages too, so this module self-initializes at pack
      // evaluation below instead of via App.Studio.Projekt.initialize() and
      // must not double-bind if the pack is evaluated again.
      if (window.studioPreviewModeInitialized) return

      window.studioPreviewModeInitialized = true;

      const $document = $(document);
      $document.on("click", ".js-studio-preview-mode-button", this.handleViewModeToggle.bind(this));
      $document.on("turbolinks:load", this.applyStoredViewMode.bind(this));

      this.observer = new MutationObserver(this.applyToLoadedContent.bind(this));
    },

    // The cookie keeps the user view across pages and reloads: the server
    // renders the body with -preview-mode, what only scripts hide is hidden
    // here. A page Turbolinks restores from its cache may show the other view.
    applyStoredViewMode() {
      const viewSwitch = this.getViewSwitch();

      if (!viewSwitch) return

      const userView = document.cookie.split("; ").includes(`${viewSwitch.dataset.cookie}=1`);
      const shownUserView = document.body.classList.contains("-preview-mode");

      if (!userView && !shownUserView) return

      if (userView !== shownUserView && this.reloadsOnViewSwitch()) {
        this.reloadPage();
        return;
      }

      const viewMode = userView ? "user" : "admin";

      this.selectViewModeButton($(`.js-studio-preview-mode-button[data-view-mode="${viewMode}"]`));
      this.togglePreviewMode(userView);
    },

    getViewSwitch() {
      return document.querySelector(".js-studio-view-switch");
    },

    storeViewMode(userView) {
      const cookieName = this.getViewSwitch().dataset.cookie;

      if (userView) {
        document.cookie = `${cookieName}=1; path=/; SameSite=Lax`;
      } else {
        document.cookie = `${cookieName}=; path=/; max-age=0; SameSite=Lax`;
      }
    },

    handleViewModeToggle(event) {
      event.preventDefault();

      const $clickedButton = $(event.currentTarget);
      const viewMode = $clickedButton.data("view-mode");

      if ($clickedButton.hasClass("button") && !$clickedButton.hasClass("hollow")) {
        return;
      }

      this.selectViewModeButton($clickedButton);
      this.storeViewMode(viewMode === "user");

      if (this.reloadsOnViewSwitch()) {
        this.reloadPage();
        return;
      }

      if (viewMode === "user") {
        this.togglePreviewMode(true);
      } else {
        this.togglePreviewMode(false);
      }
    },

    // A page whose server lists other records in the user view is loaded again
    // instead of hiding parts of it. The view switch of the admin topbar carries
    // the marker: navigation, counts and cards of every page list for the viewer.
    reloadsOnViewSwitch() {
      return document.querySelector(".js-studio-reload-on-view-switch") !== null;
    },

    reloadPage() {
      Turbolinks.visit(window.location.href, { action: "replace" });
    },

    selectViewModeButton($button) {
      $(".js-studio-preview-mode-button").removeClass("-selected").attr("aria-checked", "false");
      $button.addClass("-selected").attr("aria-checked", "true");
    },

    togglePreviewMode(activated) {
      document.body.classList.toggle("-preview-mode", activated);

      const previewModeEnabled = document.body.classList.contains("-preview-mode");
      const sdgList = document.querySelector(".js-sidebar-card .js-sdg-goal-tag-list");
      const anyCheckedSDG = sdgList ? sdgList.querySelector("input:checked") : false;
      const sdgSidebarCard = sdgList ? sdgList.closest(".js-sidebar-card") : null;
      const categoriesList = document.querySelector(".js-sidebar-card .categories--simple-selector");
      const anyCheckedCategory = categoriesList ? categoriesList.querySelector(".js-add-tag-link.selected") : false;
      const categoriesSidebarCard = categoriesList ? categoriesList.closest(".js-sidebar-card") : null;
      // Only the tabs of the bar: the name of the phase in its head carries the class too.
      const deactivatedPhases = document.querySelectorAll(".js-phase-tabs .js-projekt-phase-tab.-deactivated");

      $(".js-sidebar-card-edit-link").toggle(!previewModeEnabled);
      $(".projekt-banner-edit-field--controlls").toggle(!previewModeEnabled);
      $(".js-projekt-footer-phase-tab--add-new").toggle(!previewModeEnabled);
      $(".js-content-block-ai-edit-popup").toggle(!previewModeEnabled);

      if (previewModeEnabled) {
        if (!anyCheckedSDG && sdgSidebarCard) {
          $(sdgSidebarCard).hide();
        }
        if (!anyCheckedCategory && categoriesSidebarCard) {
          $(categoriesSidebarCard).hide();
        }

        $(deactivatedPhases).hide();
      } else {
        if (sdgSidebarCard) {
          $(sdgSidebarCard).show();
        }
        if (categoriesSidebarCard) {
          $(categoriesSidebarCard).show();
        }

        $(deactivatedPhases).show();
      }

      this.toggleEmptyContentBlocks(previewModeEnabled);
      this.markEmptyHeadFields(previewModeEnabled);
      this.markPollPagesLeft(previewModeEnabled);
      this.watchLoadedContent(previewModeEnabled);

      // Tabs that left or came back change whether the phase bar needs its arrows.
      if (App.PhaseTabs) App.PhaseTabs.update();
      // A page loaded in the user view keeps the class of the body, so the sidebar of a
      // phase tab is measured again once the cards it hides are gone.
      if (App.PhaseTabSidebar) App.PhaseTabSidebar.update();
    },

    // A field of the project head without text (mostly the subtitle) is not there for citizens.
    // Asked on every switch: the field may have been filled in meanwhile.
    markEmptyHeadFields(previewModeEnabled) {
      document.querySelectorAll(".custom-page--banner .projekt-banner-edit-field-container").forEach((field) => {
        const content = field.querySelector(".projekt-banner-edit-field-content");
        const empty = !content || content.textContent.trim().length === 0;

        field.classList.toggle("-preview-empty", previewModeEnabled && empty);
      });
    },

    // The pages of a poll a citizen may open: where only the page shown is left, the list goes,
    // and the box with it once it holds no number either.
    markPollPagesLeft(previewModeEnabled) {
      document.querySelectorAll(".dt-poll-insights").forEach((box) => {
        const items = box.querySelectorAll(".dt-poll-insights--links > li");
        const open = Array.prototype.filter.call(items, (item) =>
          !item.querySelector(".-current, .dt-poll-insights--flag.-hidden-from-public")
        );
        const onlyCurrent = previewModeEnabled && open.length === 0;

        box.classList.toggle("-preview-only-current", onlyCurrent);
        box.classList.toggle("-preview-empty", onlyCurrent && !box.querySelector(".dt-poll-insights--count"));
      });
    },

    // What comes later into the page (another phase, a filtered list, the next entries) comes
    // as the administrator sees it, so the user view hides it again.
    watchLoadedContent(on) {
      if (on) {
        this.observer.observe(document.body, { childList: true, subtree: true });
      } else {
        this.observer.disconnect();
      }
    },

    applyToLoadedContent(mutations) {
      const added = mutations.some((mutation) =>
        Array.prototype.some.call(mutation.addedNodes, (node) => node.nodeType === Node.ELEMENT_NODE)
      );

      if (!added || this.applyQueued) return;

      this.applyQueued = true;
      window.requestAnimationFrame(() => {
        this.applyQueued = false;

        if (document.body.classList.contains("-preview-mode")) this.togglePreviewMode(true);
      });
    },

    toggleEmptyContentBlocks(previewModeEnabled) {
      if (previewModeEnabled) {
        const contentBlocks = document.querySelectorAll(".js-content-block");
        contentBlocks.forEach((block) => this.hideContentBlockVisitorsDontSee(block));
      } else {
        document.querySelectorAll(".-hidden-by-preview").forEach((element) => {
          element.classList.remove("-hidden-by-preview");
          $(element).show();
        });
      }
    },

    // Empty blocks and blocks switched off via the eye or outside their period
    // are both missing for citizens, so a sidebar card holding one goes too.
    hideContentBlockVisitorsDontSee(block) {
      const hasContent = block.textContent.trim().length > 0 ||
        block.querySelector("img, iframe, video, embed, svg, canvas");

      if (hasContent && !this.isHiddenFromVisitors(block)) return;

      const sidebarCard = block.closest(".js-sidebar-card");
      const targetElement = sidebarCard || block;

      targetElement.classList.add("-hidden-by-preview");
      $(targetElement).hide();
    },

    isHiddenFromVisitors(block) {
      const wrapper = block.closest(".js-content-block-wrapper");

      if (!wrapper || !wrapper.dataset.visibilityStatus) return false

      return wrapper.dataset.visibilityStatus !== "visible";
    },
  };

  App.Studio.PreviewMode.initialize();
}).call(this);
