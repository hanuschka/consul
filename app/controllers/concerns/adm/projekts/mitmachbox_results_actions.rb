# The results tab of a Mitmachbox phase: the live figures of the phase's survey
# (summary, timeline, one card per question), read from the platform's
# management API, narrowed by channel, language and basis, and the CSV export
# of all answers.
#
# Included by PhasesController next to MitmachboxPhaseActions, whose
# mitmachbox_breadcrumbs and authorize_phase it uses.
module Adm::Projekts::MitmachboxResultsActions
  extend ActiveSupport::Concern
  include Adm::Projekts::MitmachboxErrorHandling

  # The marker the minute refresh puts on its URL (see
  # Mitmachbox results helper#mitmachbox_refresh_url).
  REFRESH_PARAM = "refresh".freeze

  included do
    # Before everything else, so that a refusal raised by any later callback
    # (sign-in, rights) sees the format the request is answered in.
    prepend_before_action :answer_html_unless_refresh, only: :mitmachbox_results
  end

  def mitmachbox_results
    authorize_phase(:update?)
    @breadcrumbs = mitmachbox_breadcrumbs(t(".title"))

    unless Mitmachbox.configured? && @projekt_phase.remote_survey_created?
      head :no_content if request.format.turbo_stream?
      return
    end

    @filter = Mitmachbox::ResultsFilter.from_params(params)
    load_mitmachbox_results
    # The minute refresh (turbo stream) only ever replaces figures that are
    # already on screen: when there is nothing to show, or the platform fails,
    # the page stays as it is, without a flash.
    head :no_content if request.format.turbo_stream? && (@results.nil? || @results["version"].nil?)
    @new_version = new_version_published? if request.format.turbo_stream? && !performed?
  end

  # An error goes back to the results tab (not the concern's redirect to the
  # overview) with the tab's own sentence; the tab's GET renders errors inline,
  # so there is no redirect loop.
  def mitmachbox_results_export
    authorize_phase(:update?)
    csv = mitmachbox_client.results.export_csv(@projekt_phase.mitmachbox_survey_id)

    send_data csv,
      filename: "mitmachbox-ergebnisse-#{@projekt_phase.id}-#{Time.zone.today}.csv",
      type: "text/csv"
  rescue Mitmachbox::Error => e
    redirect_to mitmachbox_results_adm_projekts_phase_path(@projekt_phase), alert: helpers.mitmachbox_results_error_title(e)
  end

  private

    # Only the minute refresh (its URL carries refresh=1 and it accepts a turbo
    # stream) gets the stream. Every other request answers with the page, also
    # one that accepts a turbo stream: Turbo follows the redirect of a form
    # (e.g. removing duplicates) with the Accept header of the form, and that
    # request has to show the flash instead of patching figures and consuming it.
    def answer_html_unless_refresh
      request.format = :html unless refresh_request?
    end

    def refresh_request?
      request.format.turbo_stream? && params[REFRESH_PARAM] == "1"
    end

    # The page names the version it shows (refresh URL, `version`). When the
    # survey has published another one since, the question ids of the page are
    # gone and the refresh has to bring the new cards. A page without the
    # parameter (opened before this was added) counts as current.
    def new_version_published?
      shown = params[:version]
      shown.is_a?(String) && shown.present? && shown != @results.dig("version", "id").to_s
    end

    # The figures are cached for 50 seconds per survey and filter, so several
    # editors do not each hit the platform. A failure is rendered on the tab
    # (a redirect would loop), except a bookmarked filter the survey no longer
    # knows: that falls back to the unfiltered tab. Neither applies to the
    # turbo stream of the minute refresh, which just skips the beat.
    def load_mitmachbox_results
      survey_id = @projekt_phase.mitmachbox_survey_id
      @results = Mitmachbox::ResultsCache.fetch(survey_id, :results, @filter.api_query) do
        mitmachbox_client.results.find(survey_id, **@filter.api_query)
      end
      @timeline = Mitmachbox::ResultsTimeline.new(@results, view: @filter.view, day: @filter.day) if @results["version"]
      load_mitmachbox_suspicious if @results["responses_total"].to_i.positive?
    # This rescue runs before the rescue_from of MitmachboxErrorHandling: an
    # error inside this method answers 204 for the stream (and renders inline
    # for HTML), while an error raised in a before_action still goes through
    # rescue_from and its redirect with a flash.
    rescue Mitmachbox::Error => e
      if request.format.turbo_stream?
        @mitmachbox_error = e
      elsif unknown_results_filter?(e)
        redirect_to mitmachbox_results_adm_projekts_phase_path(@projekt_phase), alert: t("adm.projekts.phases.mitmachbox_results.filter_reset_notice")
      else
        @mitmachbox_error = e
      end
    end

    # The duplicates notice is no part of the filtered figures: the platform
    # reads the whole survey. Cached with the other figures. A failure leaves
    # the notice out, the results still render (page and stream alike).
    def load_mitmachbox_suspicious
      survey_id = @projekt_phase.mitmachbox_survey_id
      @suspicious = Mitmachbox::ResultsCache.fetch(survey_id, :suspicious) do
        mitmachbox_client.suspicious_responses.find(survey_id)
      end
    rescue Mitmachbox::Error
      @suspicious = nil
    end

    # The platform answers 400 for a language or channel it does not know
    # (a removed language in an old link). View and day are no filter.
    def unknown_results_filter?(error)
      error.is_a?(Mitmachbox::ApiError) && error.http_status == 400 && @filter.active?
    end
end
