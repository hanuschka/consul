require "rails_helper"

describe Projekts::CopyJob do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:source) { create(:projekt, name: "Radweg Nord") }

  def copy_of(projekt, user: admin)
    copy = Projekts::DispatchCopy.call(source: projekt, user: user).projekt
    Projekts::CopyJob.perform_now(projekt.id, copy.id)
    copy.reload
  end

  def poll_of(phase)
    Poll.find_by!(projekt_phase_id: phase.id)
  end

  describe "the copy itself" do
    it "is named after the source, sits beside it and remembers where it came from" do
      parent = create(:projekt)
      source.update!(parent: parent)

      copy = copy_of(source)

      expect(copy.name).to eq I18n.t("adm.projekts.projekts.copy.copy_name", name: "Radweg Nord")
      expect(copy.parent).to eq parent
      expect(copy.copied_from_projekt).to eq source
      expect(copy.author).to eq admin
      expect(copy.copy_status).to eq "completed"
    end

    it "completes even when reindexing the copy fails" do
      copy = Projekts::DispatchCopy.call(source: source, user: admin).projekt
      allow(Projekt).to receive(:reindex_search).and_raise(ActiveRecord::StatementTimeout)

      Projekts::CopyJob.perform_now(source.id, copy.id)

      expect(copy.reload.copy_status).to eq "completed"
    end

    it "stays out of public view until it is activated" do
      source.update!(activated: true, show_in_navigation: true, show_in_overview_page: true,
                     show_in_homepage: true)

      copy = copy_of(source)

      expect(copy).to have_attributes(activated: false, show_in_navigation: false,
                                      show_in_overview_page: false, show_in_homepage: false)
      expect(copy.projekt_settings.find_by!(key: "projekt_feature.general.allow_indexing").value).to eq ""
    end

    it "gets a published page of its own with its own title and slug" do
      source.page.update!(content: "<p>Worum es geht</p>")

      copy = copy_of(source)

      expect(copy.page).not_to eq source.page
      expect(copy.page.status).to eq "published"
      expect(copy.page.title).to eq copy.name
      expect(copy.page.slug).not_to eq source.page.slug
      expect(copy.page.content).to eq "<p>Worum es geht</p>"
      expect(source.page.reload.title).to eq "Radweg Nord"
    end

    it "takes over the settings of the source" do
      source.projekt_settings.find_by!(key: "projekt_feature.general.allow_downvoting_comments").update!(value: "")

      copy = copy_of(source)

      expect(copy.projekt_settings.find_by!(key: "projekt_feature.general.allow_downvoting_comments").value).to eq ""
    end

    it "takes over the projekt managers with their permissions" do
      assignment = create(:projekt_manager_assignment, :manage, projekt: source)

      copy = copy_of(source)

      copied = copy.projekt_manager_assignments.find_by!(projekt_manager_id: assignment.projekt_manager_id)
      expect(copied.permissions).to include("manage")
    end

    it "takes over the group restrictions and tags of the source" do
      group_value = create(:individual_group_value)
      source.individual_group_values << group_value
      source.update!(tag_list: ["Verkehr"])

      copy = copy_of(source)

      expect(copy.individual_group_values).to eq [group_value]
      expect(copy.tag_list).to eq ["Verkehr"]
    end

    it "leaves the sub-projekts of the source where they are" do
      child = create(:projekt, parent: source)

      copy = copy_of(source)

      expect(copy.children).to be_empty
      expect(child.reload.parent).to eq source
    end
  end

  describe "phases" do
    it "copies each phase with its type, dates and restrictions" do
      group_value = create(:individual_group_value)
      phase = create(:proposal_phase, projekt: source, start_date: Date.new(2026, 3, 1), end_date: Date.new(2026, 4, 30))
      phase.individual_group_values << group_value

      copy = copy_of(source)

      copied = copy.projekt_phases.sole
      expect(copied).to be_a ProjektPhase::ProposalPhase
      expect(copied.id).not_to eq phase.id
      expect(copied).to have_attributes(start_date: Date.new(2026, 3, 1), end_date: Date.new(2026, 4, 30))
      expect(copied.individual_group_values).to eq [group_value]
    end

    it "takes over every language of a question and never has the authored one translated back" do
      allow(Deepl).to receive(:configured?).and_return(true)
      allow_any_instance_of(RemoteTranslation).to receive(:enqueue_remote_translation)
      phase = create(:voting_phase, projekt: source)
      question = create(:poll_question, poll: poll_of(phase), title: "Which colour?")
      MachineTranslation.suppress { Globalize.with_locale(:de) { question.update!(title: "Welche Farbe?") } }

      copied = poll_of(copy_of(source).projekt_phases.sole).questions.sole

      expect(copied.translations.order(:created_at, :id).pluck(:locale, :title))
        .to eq [["en", "Which colour?"], ["de", "Welche Farbe?"]]
      expect(RemoteTranslation.where(remote_translatable: copied, locale: %w[en de])).to be_empty
    end

    it "copies the polls of a voting phase with their questions and answers" do
      phase = create(:voting_phase, projekt: source)
      question = create(:poll_question, poll: poll_of(phase), title: "Welche Farbe?")
      create(:poll_question_answer, question: question, title: "Grün")
      create(:poll_question_answer, question: question, title: "Blau")
      poll_image = poll_of(phase).build_image(user: admin, ai_generated: true)
      poll_image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      poll_image.save!(validate: false)

      copy = copy_of(source)

      copied_poll = poll_of(copy.projekt_phases.sole)
      expect(Poll.where(projekt_phase_id: copy.projekt_phases.sole.id).count).to eq 1
      expect(copied_poll.image.ai_generated).to be true
      expect(copied_poll.questions.map(&:title)).to eq ["Welche Farbe?"]
      expect(copied_poll.questions.sole.question_answers.map(&:title)).to match_array %w[Grün Blau]
      expect(question.reload.poll).to eq poll_of(phase)
    end

    it "copies a matrix question with its rows and answers" do
      phase = create(:voting_phase, projekt: source)
      matrix = create(:poll_question, :matrix, poll: poll_of(phase), title: "Wie zufrieden?",
                                               votation_type: VotationType.new(vote_type: :matrix, max_votes: 2))
      Polls::MatrixBuilder.new(matrix, rows: "Parken\nRadwege", answers: "gut\nmittel\nschlecht",
                                       vote_type: "multiple", max_votes: 2).call

      copy = copy_of(source)

      copied = poll_of(copy.projekt_phases.sole).questions.sole
      expect(copied.id).not_to eq matrix.id
      expect(copied).to be_matrix_question
      expect(copied.votation_type.max_votes).to eq 2
      expect(copied.rows.map(&:title)).to eq %w[Parken Radwege]
      expect(copied.question_answers.sort_by(&:given_order).map(&:title)).to eq %w[gut mittel schlecht]
      expect(matrix.reload.rows.size).to eq 2
    end

    it "hangs a copied sub-question under the copied parent, not under the one of the source" do
      poll = poll_of(create(:voting_phase, projekt: source))
      bundle = create(:poll_question, poll: poll, title: "Der Spielplatz", bundle_question: true)
      nested = create(:poll_question, poll: poll, title: "Wie oft kommen Sie?", parent_question: bundle)

      copy = copy_of(source)

      questions = poll_of(copy.projekt_phases.sole).questions
      copied_bundle = questions.find_by!(title: "Der Spielplatz")
      copied_nested = questions.find_by!(title: "Wie oft kommen Sie?")
      expect(copied_bundle).not_to eq bundle
      expect(copied_nested.parent_question).to eq copied_bundle
      expect(nested.reload.parent_question).to eq bundle
    end

    it "copies the events of a phase" do
      phase = create(:projekt_phase, projekt: source, type: "ProjektPhase::EventPhase")
      create(:projekt_event, projekt_phase: phase, title: "Ortstermin")

      copy = copy_of(source)

      expect(ProjektEvent.where(projekt_phase_id: copy.projekt_phases.sole.id).map(&:title)).to eq ["Ortstermin"]
    end

    it "leaves out everything participants contributed" do
      phase = create(:proposal_phase, projekt: source)
      create(:proposal, projekt_phase: phase)

      copy = copy_of(source)

      expect(Proposal.where(projekt_phase_id: copy.projekt_phases.sole.id)).to be_empty
      expect(Proposal.where(projekt_phase_id: phase.id).count).to eq 1
    end

    it "leaves the questions of a question phase behind" do
      phase = create(:projekt_phase, projekt: source, type: "ProjektPhase::QuestionPhase")
      ProjektQuestion.create!(projekt_phase: phase, title: "Was fehlt im Viertel?", author: admin)

      copy = copy_of(source)

      expect(ProjektQuestion.where(projekt_phase_id: copy.projekt_phases.sole.id)).to be_empty
    end

    it "leaves the draft texts of a legislation phase behind" do
      phase = ProjektPhase::LegislationPhase.create!(projekt: source).reload
      phase.legislation_process.draft_versions.create!(title: "Satzung", body: "Paragraph 1", status: "published")

      copy = copy_of(source)

      expect(copy.projekt_phases.sole.legislation_process.draft_versions).to be_empty
    end
  end

  describe "content blocks" do
    it "copies them with keys of the copy and points their map embeds at the copied phase" do
      phase = create(:proposal_phase, projekt: source)
      create(:site_customization_content_block,
             projekt: source,
             key: SiteCustomization::ContentBlock.generate_projekt_key(source.id, 1),
             body: %(<div class="js-projekt-map-embed" data-map-phase-id="#{phase.id}"></div>))

      copy = copy_of(source)

      copied_block = SiteCustomization::ContentBlock.find_by!(projekt_id: copy.id)
      copied_phase = copy.projekt_phases.sole
      expect(copied_block.key).to start_with "projekt_content_block_#{copy.id}_"
      expect(copied_block.body).to include %(data-map-phase-id="#{copied_phase.id}")
      expect(SiteCustomization::ContentBlock.where(projekt_id: source.id).count).to eq 1
    end
  end

  describe "admin images" do
    it "copies the image credit, so a copied content block still shows it" do
      image = create(:admin_image, projekt: source, credits: "©Stadt Jena", width: 1200)
      create(:site_customization_content_block,
             projekt: source,
             key: SiteCustomization::ContentBlock.generate_projekt_key(source.id, 1),
             body: %(<p><img src="#{image.content_block_thumb_url}"></p>))

      copy = copy_of(source)

      copied_image = AdminImage.find_by!(projekt_id: copy.id)
      copied_block = SiteCustomization::ContentBlock.find_by!(projekt_id: copy.id)
      labelled = ContentBlocks::ImageCredits.apply(copied_block.body) { |credits| "<i>#{credits}</i>" }

      expect(copied_image.credits).to eq "©Stadt Jena"
      expect(copied_block.body).to include(copied_image.storage_data.blob.key)
      expect(labelled).to include("<i>©Stadt Jena</i>")

      image.update!(credits: "")

      expect(ContentBlocks::ImageCredits.apply(copied_block.body) { |credits| "<i>#{credits}</i>" })
        .to include("<i>©Stadt Jena</i>")
    end
  end

  describe "content that breaks a rule introduced after it was saved" do
    let(:source_poll) { poll_of(create(:voting_phase, projekt: source)) }

    def store_poll_image(filename)
      image = source_poll.build_image(user: admin, title: "Stadtpark")
      image.attachment.attach(io: file_fixture(filename).open, filename: filename)
      image.save!(validate: false)
    end

    it "takes over a subtitle that is too long" do
      source.page.translations.first.update_columns(subtitle: "a" * 250)

      copy = copy_of(source)

      expect(copy.copy_status).to eq "completed"
      expect(copy.page.subtitle).to eq("a" * 250)
      expect(copy.page.title).to eq copy.name
    end

    it "takes over the header image of a page whose subtitle is too long" do
      source.page.landing_desktop_header_image.attach(io: file_fixture("clippy.jpg").open,
                                                      filename: "clippy.jpg")
      source.page.translations.first.update_columns(subtitle: "a" * 250)

      copy = copy_of(source)

      expect(copy.page.landing_desktop_header_image).to be_attached
    end

    it "takes over a poll image that is too small" do
      store_poll_image("logo_header.png")

      copy = copy_of(source)

      expect(copy.copy_status).to eq "completed"
      expect(poll_of(copy.projekt_phases.sole).image.attachment.filename.to_s).to eq "logo_header.png"
    end

    it "takes over a poll image that is too large" do
      store_poll_image("clippy.jpg")
      allow_any_instance_of(Image).to receive(:max_file_size).and_return(0.001)

      copy = copy_of(source)

      expect(copy.copy_status).to eq "completed"
      expect(poll_of(copy.projekt_phases.sole).image.attachment.filename.to_s).to eq "clippy.jpg"
    end

    it "is still refused when the projekt comes from another instance" do
      source.page.translations.first.update_columns(subtitle: "a" * 250)
      bundle = Projekts::Exporting::SanitizeBundle.call(
        bundle: Projekts::SerializeForCopy.call(source: source)
      )
      target = create(:projekt, name: "Import")

      result = Projekts::CrossInstanceImport::ImportService.call(bundle: bundle, target: target)

      expect(result).not_to be_success
      expect(result.error).to include(I18n.t("errors.messages.too_long", count: 200))
      expect(target.page.reload.subtitle).to be_blank
    end
  end

  describe "when the copy fails" do
    it "keeps none of the copied content and records the reason" do
      create(:proposal_phase, projekt: source)
      allow(Projekts::Copying::ContentBlockCopier).to receive(:call).and_raise("Speicher voll")

      copy = copy_of(source)

      expect(copy.copy_status).to eq "failed"
      expect(copy.copy_data).to eq("error" => { "class" => "RuntimeError", "message" => "Speicher voll" })
      expect(copy.projekt_phases).to be_empty
      expect(copy.activated).to be false
    end

    it "fails when the source was deleted before the copy started" do
      copy = Projekts::DispatchCopy.call(source: source, user: admin).projekt
      source_id = source.id
      source.destroy!

      Projekts::CopyJob.perform_now(source_id, copy.id)

      expect(copy.reload.copy_status).to eq "failed"
      expect(copy.copy_data).to eq("error" => { "message" => "source projekt no longer exists" })
    end
  end
end
