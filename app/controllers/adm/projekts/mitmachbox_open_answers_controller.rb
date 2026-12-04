# The free texts of one question on the results tab: listed page by page in a
# lazy frame, hidden or shown, deleted, and exported as CSV.
#
# A free text is citizen input that may contain personal data. It is read from
# the platform on every request and rendered escaped, and it is never cached,
# stored, flashed, logged or put into a URL or a DOM id: the requests carry
# only ids, the filter's channel and language, a count, and the fixed
# sentences below answer the writes. Everything is behind the phase's update
# right, and no response may be kept by the browser.
class Adm::Projekts::MitmachboxOpenAnswersController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxPhaseScoped

  # The platform's page size.
  PER_PAGE = 50
  # How many earlier pages "Mehr laden" may fetch to make up for deleted texts
  # (that is up to 100 texts); beyond it the frame is reloaded from page 1.
  MAX_CATCH_UP_PAGES = 2
  # A page far beyond the last one carries no text, only the total.
  COUNT_ONLY_PAGE = 1_000_000
  I18N_SCOPE = Adm::Projekts::MitmachboxResultsHelper::OPEN_ANSWERS_I18N_SCOPE

  before_action :no_store
  before_action :set_question_id
  before_action :require_question_id, only: :index
  before_action :set_answer_id, only: %i[update destroy]
  before_action :set_filter

  helper Adm::Projekts::MitmachboxResultsHelper

  def index
    # Authorized per phase by the concern; there is no record scope here.
    skip_policy_scope
    @page = [params[:page].to_s.to_i, 1].max

    listing = list_page(@page)
    @items = Array(listing["items"])
    @total = listing["total"].to_i
    if request.format.turbo_stream?
      catch_up_missed_texts
    else
      @hidden = hidden_count(@items, @total)
    end
  # Answered with status 200 and rendered inside the frame, so the frame shows
  # the fixed sentence of the failure instead of an error page. (Turbo 8 would
  # render a matching frame from an error response too, but a response without
  # one ends as "Content missing".) The sentence is a fixed one.
  rescue Mitmachbox::Error
    @items = []
    @total = 0
    @reload = false
    @notice = { text: t("#{I18N_SCOPE}.load_failed"), kind: :error }
  end

  def update
    return head :bad_request unless %w[true false].include?(params[:hidden])

    hidden = params[:hidden] == "true"
    @item = mitmachbox_client.open_answers.update(survey_id, @answer_id, hidden: hidden)
    Mitmachbox::ResultsCache.expire(survey_id)
    @notice = { text: t("#{I18N_SCOPE}.#{hidden ? 'hidden_done' : 'shown_done'}"), kind: :success }

    respond_to do |format|
      format.turbo_stream { @total, @hidden = current_counts }
      format.html { redirect_to results_tab_path, notice: @notice[:text] }
    end
  rescue Mitmachbox::NotFoundError
    answer_gone
  rescue Mitmachbox::Error => e
    write_failed(e, "change_failed")
  end

  def destroy
    mitmachbox_client.open_answers.delete(survey_id, @answer_id)
    Mitmachbox::ResultsCache.expire(survey_id)
    @notice = { text: t("#{I18N_SCOPE}.deleted_done"), kind: :success }

    respond_to do |format|
      format.turbo_stream { @total, @hidden = current_counts }
      format.html { redirect_to results_tab_path, notice: @notice[:text] }
    end
  rescue Mitmachbox::NotFoundError
    answer_gone
  rescue Mitmachbox::Error => e
    write_failed(e, "delete_failed")
  end

  # Hidden texts are included: everyone who reaches the tab edits the phase.
  def export
    csv = mitmachbox_client.open_answers.export_csv(survey_id, include_hidden: true)

    send_data csv,
      filename: "mitmachbox-eigene-antworten-#{@projekt_phase.id}-#{Time.zone.today}.csv",
      type: "text/csv"
  end

  private

    def survey_id
      @projekt_phase.mitmachbox_survey_id
    end

    def results_tab_path
      mitmachbox_results_adm_projekts_phase_path(@projekt_phase)
    end

    # The texts are citizen input: the editor's browser keeps none of them.
    def no_store
      response.headers["Cache-Control"] = "no-store"
    end

    # Errors outside the actions' own rescue (the export) go back to the
    # results tab, whose GET renders an API error inline.
    def mitmachbox_error_redirect_path
      results_tab_path
    end

    # Whole number from the URL, 0 for anything else ("12\"><x" is 12).
    def integer_param(value)
      value.is_a?(String) ? value.to_i : 0
    end

    def set_question_id
      @question_id = integer_param(params[:question_id])
    end

    def require_question_id
      head :not_found unless @question_id.positive?
    end

    def set_answer_id
      @answer_id = integer_param(params[:id])
      head :not_found unless @answer_id.positive?
    end

    def set_filter
      @filter = Mitmachbox::ResultsFilter.from_params(params)
    end

    def list_page(page)
      mitmachbox_client.open_answers.list(
        survey_id, question_id: @question_id, page: page, include_hidden: true, **@filter.open_answers_query
      )
    end

    # The platform pages by offset. When texts were deleted after the link was
    # rendered (the link carries the total it saw), every later text moved up,
    # and page N no longer starts at the first text the list lacks: the texts
    # between would never show. The total fell by the number of texts removed
    # from the part the list holds, so the first missing text sits that many
    # places before page N. The earlier pages are fetched and the texts from
    # there on are put in front of page N. Texts that arrived meanwhile only
    # push later texts back, which at worst repeats a row that Turbo drops by
    # its id.
    def catch_up_missed_texts
      missed = params[:total].to_s.to_i - @total
      return unless missed.positive? && @page > 1

      first_missing = [((@page - 1) * PER_PAGE) - missed, 0].max
      first_page = (first_missing / PER_PAGE) + 1

      if @page - first_page > MAX_CATCH_UP_PAGES
        reload_from_start
      else
        earlier = (first_page...@page).flat_map { |page| Array(list_page(page)["items"]) }
        @items = earlier.drop(first_missing % PER_PAGE) + @items
      end
    end

    # Too many deletes to make up for: the frame starts again from page 1.
    def reload_from_start
      @page = 1
      listing = list_page(1)
      @items = Array(listing["items"])
      @total = listing["total"].to_i
      @hidden = hidden_count(@items, @total)
      @reload = true
    end

    # The counts in the frame's title after a write, all texts and the hidden
    # ones, or nil when the platform does not answer (the title then keeps its
    # numbers).
    def current_counts
      total = list_page(COUNT_ONLY_PAGE)["total"]&.to_i
      return [nil, nil] if total.nil?

      [total, total - visible_count]
    rescue Mitmachbox::Error
      [nil, nil]
    end

    # How many of the listed texts are hidden: from the page when it holds
    # them all, otherwise all texts less one count of the visible ones; nil
    # when the platform cannot say (the title then shows the plain count).
    def hidden_count(items, total)
      return items.count { |item| item["hidden"] } if items.size >= total

      total - visible_count
    rescue Mitmachbox::Error
      nil
    end

    # The visible texts of the question under the same filter.
    def visible_count
      mitmachbox_client.open_answers.list(
        survey_id, question_id: @question_id, page: COUNT_ONLY_PAGE, **@filter.open_answers_query
      )["total"].to_i
    end

    # Another admin deleted the text meanwhile: the row goes, the figures are
    # stale, and the frame says so.
    def answer_gone
      Mitmachbox::ResultsCache.expire(survey_id)
      @notice = { text: t("#{I18N_SCOPE}.gone"), kind: :error }

      if request.format.turbo_stream?
        render turbo_stream: [helpers.mitmachbox_open_answers_notice_stream(@question_id, @notice),
                              turbo_stream.remove("mitmachbox-open-answer-#{@answer_id}")].compact
      else
        redirect_to results_tab_path, alert: @notice[:text]
      end
    end

    # A stream that knows the question shows the failure in the frame and
    # leaves the row; anything else goes back to the results tab.
    def write_failed(error, key)
      text = mitmachbox_write_failed_text(t("#{I18N_SCOPE}.#{key}"), error)

      if request.format.turbo_stream? && @question_id.positive?
        @notice = { text: text, kind: :error }
        render turbo_stream: helpers.mitmachbox_open_answers_notice_stream(@question_id, @notice)
      else
        redirect_to results_tab_path, alert: text
      end
    end
end
