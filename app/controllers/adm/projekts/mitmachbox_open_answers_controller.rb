# The free texts of one question on the results tab: listed page by page in a
# lazy frame, hidden or shown, deleted, and exported as CSV.
#
# A free text is citizen input that may contain personal data. It is read from
# the platform on every request and rendered escaped, and it is never cached,
# stored, flashed, logged or put into a URL or a DOM id: the requests carry
# only ids, the filter's channel and language, and the fixed sentences below
# answer the writes. Everything is behind the phase's update right.
class Adm::Projekts::MitmachboxOpenAnswersController < Adm::Projekts::BaseController
  include Adm::Projekts::MitmachboxPhaseScoped

  # The platform's page size.
  PER_PAGE = 50
  I18N_SCOPE = Adm::Projekts::MitmachboxResultsHelper::OPEN_ANSWERS_I18N_SCOPE

  before_action :set_question_id
  before_action :require_question_id, only: :index
  before_action :set_answer_id, only: %i[update destroy]

  helper Adm::Projekts::MitmachboxResultsHelper

  def index
    # Authorized per phase by the concern; there is no record scope here.
    skip_policy_scope
    @filter = Mitmachbox::ResultsFilter.from_params(params)
    @page = [params[:page].to_s.to_i, 1].max

    listing = mitmachbox_client.open_answers.list(
      survey_id, question_id: @question_id, page: @page, include_hidden: true, **@filter.open_answers_query
    )
    @items = Array(listing["items"])
    @total = listing["total"].to_i
  # Rendered inside the frame with status 200: Turbo shows a failed response
  # of a frame as "Content missing". The text of the failure is a fixed one.
  rescue Mitmachbox::Error
    @items = []
    @total = 0
    @notice = { text: t("#{I18N_SCOPE}.load_failed"), kind: :error }
  end

  def update
    return head :bad_request unless %w[true false].include?(params[:hidden])

    hidden = params[:hidden] == "true"
    @item = mitmachbox_client.open_answers.update(survey_id, @answer_id, hidden: hidden)
    Mitmachbox::ResultsCache.expire(survey_id)
    @notice = { text: t("#{I18N_SCOPE}.#{hidden ? 'hidden_done' : 'shown_done'}"), kind: :success }

    respond_to do |format|
      format.turbo_stream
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
      format.turbo_stream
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

    # Another admin deleted the text meanwhile: the row goes, the figures are
    # stale, and the frame says so.
    def answer_gone
      Mitmachbox::ResultsCache.expire(survey_id)
      @notice = { text: t("#{I18N_SCOPE}.gone"), kind: :error }

      if request.format.turbo_stream?
        render turbo_stream: [notice_stream, turbo_stream.remove("mitmachbox-open-answer-#{@answer_id}")].compact
      else
        redirect_to results_tab_path, alert: @notice[:text]
      end
    end

    # A stream that knows the question shows the failure in the frame and
    # leaves the row; anything else goes back to the results tab.
    def write_failed(error, key)
      text = "#{t("#{I18N_SCOPE}.#{key}")} #{mitmachbox_error_message(error)}"

      if request.format.turbo_stream? && @question_id.positive?
        @notice = { text: text, kind: :error }
        render turbo_stream: notice_stream
      else
        redirect_to results_tab_path, alert: text
      end
    end

    # The sentence in the frame's notice, or nothing when the request does
    # not name the question.
    def notice_stream
      return unless @question_id.positive?

      turbo_stream.update helpers.mitmachbox_open_answers_dom_id(@question_id, :notice),
        partial: "adm/projekts/mitmachbox_open_answers/notice", locals: { notice: @notice }
    end
end
