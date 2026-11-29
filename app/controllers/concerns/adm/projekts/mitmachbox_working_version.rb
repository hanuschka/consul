# The questions tab shows one question list without versions: the draft when
# one exists, otherwise the published version. Changing anything forks a draft
# silently first (as the platform's own SPA does with editableVersion()), and
# the ids the form was built with are then found again in the draft by the
# lineage_key every question and option keeps across versions.
#
# Reads (load_working_version, remap_*) have no side effects; only
# ensure_draft! can create a draft, and only mutating actions call it.
module Adm::Projekts::MitmachboxWorkingVersion
  extend ActiveSupport::Concern

  # An id from the form has no counterpart in the draft any more.
  class StaleReference < StandardError; end

  included do
    rescue_from StaleReference, with: :redirect_stale_reference
  end

  private

    def load_working_version
      @survey = mitmachbox_client.surveys.find(@projekt_phase.mitmachbox_survey_id)
      @working_is_draft = @survey["draft_version"].present?
      version_ref = @survey["draft_version"].presence || @survey["current_version"]
      @working_detail = version_ref && mitmachbox_client.versions.find(@survey["id"], version_ref["id"])
    end

    # Reads the survey again first, so a draft a colleague opened since the
    # page was loaded is reused instead of forking a second one.
    def ensure_draft!
      @pre_fork_detail = @working_detail
      @survey = mitmachbox_client.surveys.find(@projekt_phase.mitmachbox_survey_id)
      created_detail = open_draft if @survey["draft_version"].blank?

      @working_detail = draft_detail(created_detail)
      @working_is_draft = true
    end

    def open_draft
      created = mitmachbox_client.versions.create(@survey["id"])
      @survey = @survey.merge("draft_version" => created.slice("id", "version_number"))
      created
    rescue Mitmachbox::ConflictError
      # Another fork won the race between our read and our create.
      @survey = mitmachbox_client.surveys.find(@projekt_phase.mitmachbox_survey_id)
      raise if @survey["draft_version"].blank?

      nil
    end

    def draft_detail(created_detail)
      draft_id = @survey["draft_version"]["id"]

      if @pre_fork_detail.present? && @pre_fork_detail["id"].to_s == draft_id.to_s
        @pre_fork_detail
      elsif created_detail&.key?("questions")
        created_detail
      else
        mitmachbox_client.versions.find(@survey["id"], draft_id)
      end
    end

    def remap_question_id(id)
      resolve_question(id)&.dig("id")
    end

    def remap_option_id(question_id, option_id)
      resolve_option(question_id, option_id)&.dig("id")
    end

    def remap_question_id!(id)
      remap_question_id(id) || raise(StaleReference)
    end

    # The question of the working version the given id stands for: the same
    # question if the id is one of the working version's, otherwise the one
    # sharing its lineage with the question the id names in the version the
    # page was built from.
    def resolve_question(id)
      return if id.blank?

      working_questions = version_questions(@working_detail)
      find_by_id(working_questions, id) || find_by_lineage(working_questions, source_question(id))
    end

    def resolve_option(question_id, option_id)
      return if option_id.blank?

      question = resolve_question(question_id)
      return if question.nil?

      working_options = Array(question["options"])
      find_by_id(working_options, option_id) ||
        find_by_lineage(working_options, source_option(question_id, option_id))
    end

    def source_question(id)
      find_by_id(version_questions(@pre_fork_detail), id) ||
        find_by_id(version_questions(published_detail), id)
    end

    def source_option(question_id, option_id)
      find_by_id(Array(source_question(question_id)&.dig("options")), option_id)
    end

    # Only fetched when an id is neither in the working version nor in the one
    # this request started from: a page built before a colleague's fork.
    def published_detail
      return @published_detail if defined?(@published_detail)

      version_ref = @survey["current_version"]
      @published_detail =
        if version_ref.present?
          known = [@working_detail, @pre_fork_detail].compact
          find_by_id(known, version_ref["id"]) ||
            mitmachbox_client.versions.find(@survey["id"], version_ref["id"])
        end
    end

    def version_questions(detail)
      Array(detail&.dig("questions"))
    end

    def find_by_id(items, id)
      items.find { |item| item["id"].to_s == id.to_s }
    end

    def find_by_lineage(items, source)
      lineage_key = source&.dig("lineage_key")
      return if lineage_key.blank?

      items.find { |item| item["lineage_key"] == lineage_key }
    end

    # A question that also sits in another round of the series keeps its
    # wording, type and answers (the platform delivers the flag per question).
    def comparison_locked?(question = @question)
      question&.dig("comparison_locked") == true
    end

    def survey_id
      @survey["id"]
    end

    def draft_id
      @survey["draft_version"]["id"]
    end

    def survey_archived?
      @survey["state"].to_s == "archived"
    end

    def questions_tab_path
      mitmachbox_questions_adm_projekts_phase_path(@projekt_phase)
    end

    def redirect_stale_reference
      redirect_to questions_tab_path, alert: t("adm.projekts.mitmachbox.errors.not_found")
    end
end
