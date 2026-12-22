// This is a manifest file that'll be compiled into application.js, which will include all the files
// listed below.
//
// Any JavaScript/Coffee file within this directory, lib/assets/javascripts, vendor/assets/javascripts,
// or any plugin's vendor/assets/javascripts directory can be referenced here using a relative path.
//
// It's not advisable to add code directly here, but if you do, it'll appear at the bottom of the
// compiled file.
//
// Read Sprockets README (https://github.com/rails/sprockets#sprockets-directives) for details
// about supported directives.
//
//= require jquery
//= require jquery-ujs
//= require jquery-ui/ui/version
//= require jquery-ui/ui/data
//= require jquery-ui/ui/keycode
//= require jquery-ui/ui/position
//= require jquery-ui/ui/scroll-parent
//= require jquery-ui/ui/unique-id
//= require jquery-ui/ui/widget
//= require jquery-ui/ui/widgets/menu
//= require jquery-ui/ui/widgets/mouse
//= require jquery-ui/ui/widgets/datepicker
//= require jquery-ui/ui/i18n/datepicker-ar
//= require jquery-ui/ui/i18n/datepicker-bs
//= require jquery-ui/ui/i18n/datepicker-cs
//= require jquery-ui/ui/i18n/datepicker-da
//= require jquery-ui/ui/i18n/datepicker-de
//= require jquery-ui/ui/i18n/datepicker-el
//= require jquery-ui/ui/i18n/datepicker-es
//= require jquery-ui/ui/i18n/datepicker-fa
//= require jquery-ui/ui/i18n/datepicker-fr
//= require jquery-ui/ui/i18n/datepicker-gl
//= require jquery-ui/ui/i18n/datepicker-he
//= require jquery-ui/ui/i18n/datepicker-hr
//= require jquery-ui/ui/i18n/datepicker-id
//= require jquery-ui/ui/i18n/datepicker-it
//= require jquery-ui/ui/i18n/datepicker-nl
//= require jquery-ui/ui/i18n/datepicker-pl
//= require jquery-ui/ui/i18n/datepicker-pt-BR
//= require jquery-ui/ui/i18n/datepicker-ru
//= require jquery-ui/ui/i18n/datepicker-sl
//= require jquery-ui/ui/i18n/datepicker-sq
//= require jquery-ui/ui/i18n/datepicker-sv
//= require jquery-ui/ui/i18n/datepicker-zh-CN
//= require jquery-ui/ui/i18n/datepicker-zh-TW
//= require jquery-ui/ui/i18n/datepicker-en-GB
//= require jquery-ui/ui/widgets/autocomplete
//= require jquery-ui/ui/widgets/sortable
//= require jquery-fileupload/basic
//= require leaflet/dist/leaflet
//= require leaflet.markercluster/dist/leaflet.markercluster
//= require foundation
//= require turbolinks
//= require turbolinks_anchors
//= require social-share-button
//= require app
//= require config/map_zoom
//= require config/map_tiles
//= require check_all_none
//= require comments
//= require foundation_extras
//= require location_changer
//= require moderator_comment
//= require moderator_debates
//= require moderator_proposals
//= require moderator_budget_investments
//= require moderator_proposal_notifications
//= require moderator_legislation_proposals
//= require gettext
//= require annotator
//= require jquery.amsify.suggestags
//= require tags
//= require participation_not_allowed
//= require advanced_search
//= require registration_form
//= require suggest
//= require forms
//= require valuation_budget_investment_form
//= require embed_video
//= require fixed_bar
//= require banners
//= require social_share
//= require checkbox_toggle
//= require markdown-it/dist/markdown-it
//= require markdown_editor
//= require html_editor
//= require cocoon
//= require answers
//= require questions
//= require legislation_admin
//= require legislation
//= require legislation_allegations
//= require legislation_annotatable
//= require legislation_draft_versions
//= require followable
//= require flaggable
//= require documentable
//= require imageable
//= require tree_navigator
//= require tag_autocomplete
//= require polls_admin
//= require map
//= require polls
//= require sortable
//= require table_sortable
//= require investment_report_alert
//= require send_newsletter_alert
//= require managers
//= require i18n
//= require globalize
//= require send_admin_notification_alert
//= require settings
//= require cookies
//= require columns_selector
//= require budget_edit_associations
//= require budget_hide_money
//= require datepicker
//= require_tree ./admin
//= require_tree ./sdg
//= require_tree ./sdg_management
//= require leaflet.locatecontrol
//= require leaflet-geosearch/dist/geosearch.umd
//= require leaflet-gesture-handling/dist/leaflet-gesture-handling
//= require Leaflet.Deflate/dist/L.Deflate
//= require @geoman-io/leaflet-geoman-free/dist/leaflet-geoman.min
//= require ckeditor5/dist/browser/ckeditor5.umd
//= require ckeditor5/dist/translations/de.umd
//= require ckeditor5/dist/translations/en.umd
//= require ckeditor5/file-upload-plugin
// require ckeditor5/file-upload-manager
//= require html2canvas/dist/html2canvas.min
//= require select2/dist/js/select2.full
//= require siriwave/dist/siriwave.umd.min
//= require cropperjs/dist/cropper
//= require leaflet.heat/dist/leaflet-heat
//= require deficiency_report_subcategories
//= require custom
//= require_tree ./custom
//= require lib/files/filter_serializer
//= require vendor_asset_urls
//= require maps/mapbox_loader
//= require_tree ./maps

window.UploadFilesPlugin = window.createUploadFilesPlugin(CKEDITOR);

var initialize_modules = function() {
  "use strict";
  App.FocusTrap.resetInert();
  App.FocusTrap.initialize();
  // The main navigation first: an error in any module below would otherwise leave the
  // bar without its overflow menu "Mehr", and the entries would wrap to a second line.
  App.ResponsiveMenu.initialize();
  App.SharedModal.reset();
  App.Map.destroy();
  App.RemoveOnMobileSections.initialize();
  App.Answers.initialize();
  App.Questions.initialize();
  App.Comments.initialize();
  App.ParticipationNotAllowed.initialize();
  App.Tags.initialize();
  App.FoundationExtras.initialize();
  App.LocationChanger.initialize();
  App.CheckAllNone.initialize();
  App.AdvancedSearch.initialize();
  App.RegistrationForm.initialize();
  App.Suggest.initialize();
  App.Forms.initialize();
  App.ValuationBudgetInvestmentForm.initialize();
  App.EmbedVideo.initialize();
  App.FixedBar.initialize();
  App.Banners.initialize();
  App.SocialShare.initialize();
  App.CheckboxToggle.initialize();
  App.MarkdownEditor.initialize();
  App.HTMLEditor.initialize();
  App.LegislationAdmin.initialize();
  App.Legislation.initialize();
  if ($(".legislation-annotatable").length) {
    App.LegislationAnnotatable.initialize();
  }
  App.TreeNavigator.initialize();
  App.Documentable.initialize();
  App.Imageable.initialize();
  App.TagAutocomplete.initialize();
  App.PollsAdmin.initialize();
  App.Map.initialize();
  App.PollMapPoints.initialize();
  App.PollMapResults.initialize();
  App.MunicipalPlansMap.initialize();
  App.OffersMap.initialize();
  App.OfferForm.initialize();
  App.PinShortText.initialize();
  App.Polls.initialize();
  App.Sortable.initialize();
  App.TableSortable.initialize();
  App.InvestmentReportAlert.initialize();
  App.SendNewsletterAlert.initialize();
  App.Managers.initialize();
  App.Globalize.initialize();
  App.SendAdminNotificationAlert.initialize();
  App.Settings.initialize();
  if ($("#js-columns-selector").length) {
    App.ColumnsSelector.initialize();
  }
  App.AdminBudgetsWizardCreationStep.initialize();
  App.BudgetEditAssociations.initialize();
  App.BudgetHideMoney.initialize();
  App.Datepicker.initialize();
  App.DeficiencyReportSubcategories.initialize();
  App.SDGRelatedListSelector.initialize();
  App.SDGManagementRelationSearch.initialize();
  App.Geozones.initialize();
  App.ExpandOverviewMap.initialize();
  App.MapRefresh.initialize();
  App.PollsCustom.initialize();
  App.PollFeedback.initialize();
  App.PollMatrix.initialize();
  App.PollAnswerView.initialize();
  App.PollGate.initialize();
  App.PollResults.initialize();
  App.RadioButtonFilter.initialize();
  App.DeficiencyReports.initialize();
  App.AccessibilityFixes.initialize();
  App.ErrorSummary.initialize();
  App.CustomPages.initialize();
  App.CustomAdmin.initialize();
  App.ModerationCustom.initialize();
  App.CopyContent.initialize();
  App.CopyDataUrl.initialize();
  App.FooterPhasesComponentCustom.initialize();
  App.RemoteLinksPushState.initialize();
  App.ProjektQuestionCustom.initialize();
  App.LivesubmitCheckboxCustom.initialize();
  App.OrbitInPopupFixCustom.initialize();
  App.DtWindow.initialize();
  App.AuthWindow.initialize();
  App.DtInfoPage.initialize();
  App.ModalNotification.initialize();
  App.VerificationForm.initialize();
  App.SharedNewButtonComponent.initialize();

  App.CustomJS.initialize();
  App.SDGCustom.initialize();
  App.IframeFilter.initialize();
  App.ClickOutWarning.initialize();
  App.Projekts.initialize();
  App.HomeTiles.initialize();
  App.MapScreenshot.initialize();
  App.RecipientGroups.initialize();

  if ($("#projekt-selector-fields").length) {
    App.ProjektSelector.initialize();
  }
};

var destroy_non_idempotent_modules = function() {
  "use strict";

  App.ColumnsSelector.destroy();
  App.Datepicker.destroy();
  App.HTMLEditor.destroy();
  App.LegislationAnnotatable.destroy();
  App.Map.destroy();
  App.MunicipalPlansMap.destroy();
  App.OffersMap.destroy();
  App.OfferForm.destroy();
  App.SocialShare.destroy();
  App.StikyHeader.destroy();
  App.PollsCustom.destroy();
  App.PollFeedback.destroy();
  App.PollAnswerView.destroy();
  App.PollGate.destroy();
  App.AuthWindow.destroy();
  App.DtWindow.destroy();
  App.DtInfoPage.destroy();
  App.PollResults.destroy();
  App.ResponsiveMenu.destroy();
  App.VoiceAssistantWidget.destroy();
  App.FocusTrap.resetInert();
  App.SharedModal.reset();
  App.SimilarContributionsCheck.destroy();
};


App.Loader.initialize();
$(document).on("turbolinks:load", initialize_modules);
$(document).on("turbolinks:before-cache", destroy_non_idempotent_modules);

window.history.scrollRestoration = 'manual';
