class Mitmachbox::SubmitWebResponseService
  def self.call(projekt_phase:, user:, survey_version_id:, answers:, access_code: nil,
                duplicate_protection: nil, language: nil, client_digest: nil)
    new(projekt_phase: projekt_phase, user: user, survey_version_id: survey_version_id,
        answers: answers, access_code: access_code, duplicate_protection: duplicate_protection,
        language: language, client_digest: client_digest).call
  end

  # client_digest: Mitmachbox::WebDigest of the participant's connection and
  # browser, for the platform's duplicate check.
  def initialize(projekt_phase:, user:, survey_version_id:, answers:, access_code: nil,
                 duplicate_protection: nil, language: nil, client_digest: nil)
    @projekt_phase = projekt_phase
    @user = user
    @survey_version_id = survey_version_id
    @answers = answers
    @access_code = access_code
    @duplicate_protection = duplicate_protection
    @language = language
    @client_digest = client_digest
  end

  # On a project with Teilnahmecodes the platform takes the code together
  # with participant_key as the participant. A refused code raises
  # Mitmachbox::ValidationError before anything is recorded here; so does a
  # code answered as a duplicate (access_code_used): the code was spent
  # before and this answer was not stored.
  #
  # A confirmation makes the platform check that the survey's project is the
  # integration's own. A survey moved into a team project fails that with
  # 403 foreign_project; the answer is then sent once more without the
  # confirmation and arrives unconfirmed, so plain answers keep working.
  # Where that project counts confirmed responses only, the platform's receipt
  # says counted: false and this answers "not_counted" instead of the
  # receipt's status ("created" or "duplicate"), so the citizen is told.
  def call
    vouched = confirmation
    fell_back = false
    receipt =
      begin
        create_response(vouched)
      rescue Mitmachbox::ForbiddenError => e
        raise unless e.api_code == "foreign_project" && vouched && @access_code.blank?

        fell_back = true
        create_response(nil)
      end
    refuse_spent_code! if @access_code.present? && receipt["status"] == "duplicate"
    record_participation!

    # Only an explicit false: a platform without the field counts as before.
    fell_back && receipt["counted"] == false ? "not_counted" : receipt["status"]
  end

  private

    # Only under "Bestätigung" does a confirmation change what counts.
    def confirmation
      return unless @duplicate_protection == "confirmation"

      Mitmachbox::ConfirmationFor.call(user: @user, phase: @projekt_phase)
    end

    def create_response(confirmation)
      client.responses.create(
        @projekt_phase.mitmachbox_survey_id,
        participant_key: participant_key,
        survey_version_id: @survey_version_id,
        answers: @answers,
        confirmation: confirmation,
        access_code: @access_code,
        language: @language,
        client_digest: @client_digest
      )
    end

    def refuse_spent_code!
      raise Mitmachbox::ValidationError.new(http_status: 422, api_code: "access_code_used")
    end

    def participant_key
      Mitmachbox.participant_key(user_id: @user.id, survey_version_id: @survey_version_id)
    end

    def record_participation!
      MitmachboxParticipation.create!(
        projekt_phase: @projekt_phase, user: @user, survey_version_id: @survey_version_id
      )
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      nil
    end

    def client
      @client ||= Mitmachbox::Client.new(anonymous: true)
    end
end
