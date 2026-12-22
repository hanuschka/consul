# What only the administration sees beside a poll and its pages (round 15, feedback of
# 04.12.): the way into the poll's questions in /adm on every page, beside the
# statistics and the standing so far the switch that shows the page to the public, and
# on the standing so far the downloads. It stands in the side card below the pages of
# the poll; on a phone, where the side card is left out, below the sheet (compact).
#
# The switch keeps the markup studio/Evaluation/base.js works on
# (.footer-evaluation-tab-toggle with its data), so it saves as before.
class Polls::ManageComponent < ApplicationComponent
  TABS = { "stats" => "poll_stats", "results" => "stats" }.freeze
  Download = Struct.new(:key, :path, :options, keyword_init: true)

  delegate :can?, :current_user, :poll_evaluation_admin?, to: :helpers
  attr_reader :poll, :current, :compact

  def initialize(poll:, current:, compact: false)
    @poll = poll
    @current = current
    @compact = compact
  end

  def render?
    phase.present? && (edit? || switch? || downloads.any?)
  end

  # Whoever may edit the phase in /adm: administrators and project managers with the
  # right to manage the project.
  def edit?
    return @edit if defined?(@edit)

    @edit = Adm::Projekts::ProjektPhasePolicy.new(current_user, phase).update?
  end

  def edit_path
    poll_questions_adm_projekts_phase_path(phase)
  end

  def switch?
    tab.present? && poll_evaluation_admin?(poll) && can?(:edit, phase.projekt)
  end

  def tab
    TABS[current]
  end

  def public?
    phase.evaluation_tab_publicly_visible?(tab)
  end

  def switch_label
    page = current == "results" && !poll.expired? ? "interim" : current

    t("custom.polls.detail.manage.public.#{page}")
  end

  def toggle_url
    toggle_evaluation_tab_visibility_adm_projekts_projekt_path(phase.projekt, format: :json)
  end

  def downloads
    @downloads ||= [].tap do |list|
      next unless current == "results" && can?(:csv_answers_votes, poll)

      list << Download.new(key: "votes", path: poll_csv_answers_votes_path(poll.id, format: :csv),
                           options: { data: { turbo: false }})
      list << Download.new(key: "answers",
                           path: poll_questions_adm_projekts_phase_path(poll.projekt_phase_id, format: :csv),
                           options: { data: { turbo: false }})

      if poll.projekt&.projekt_evaluation&.completed?
        list << Download.new(key: "pdf",
                             path: evaluation_pdf_options_adm_projekts_projekt_path(
                               poll.projekt, phase_id: poll.projekt_phase_id
                             ),
                             options: {})
      end
    end
  end

  private

    def phase
      poll.projekt_phase
    end
end
