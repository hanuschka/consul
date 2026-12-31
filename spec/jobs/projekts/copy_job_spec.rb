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

  def attach_image_and_document(record)
    [Image.new(imageable: record), Document.new(documentable: record)].each do |attachable|
      attachable.assign_attributes(title: "Plan", user: admin)
      file, type = attachable.is_a?(Image) ? ["clippy.jpg", "image/jpeg"] : ["empty.pdf", "application/pdf"]
      attachable.attachment.attach(io: file_fixture(file).open, filename: file, content_type: type)
      attachable.save!
    end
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

    it "copies the questions of a question phase in every language, without what participants added" do
      phase = create(:projekt_phase, projekt: source, type: "ProjektPhase::QuestionPhase")
      question = ProjektQuestion.create!(projekt_phase: phase, title: "What is missing?", author: admin,
                                         comments_enabled: false, show_answers_count: false)
      Globalize.with_locale(:de) { question.update!(title: "Was fehlt im Viertel?") }
      benches = question.question_options.create!(value: "Benches")
      Globalize.with_locale(:de) { benches.update!(value: "Bänke") }
      question.question_options.create!(value: "Trees")
      ProjektQuestion.create!(projekt_phase: phase, title: "What works well?", author: admin)
      ProjektQuestionAnswer.create!(question: question, question_option: benches, user: create(:user))
      create(:comment, commentable: question)

      copy = copy_of(source)

      copied = ProjektQuestion.where(projekt_phase_id: copy.projekt_phases.sole.id).sorted
      expect(copied.map(&:title)).to eq ["What is missing?", "What works well?"]
      expect(copied.first).to have_attributes(comments_enabled: false, show_answers_count: false,
                                              comments_count: 0, answers: [], comments: [])
      expect(copied.first.question_options.map(&:value)).to eq %w[Benches Trees]
      expect(copied.first.question_options.map(&:answers_count)).to eq [0, 0]
      Globalize.with_locale(:de) do
        expect(copied.first.title).to eq "Was fehlt im Viertel?"
        expect(copied.first.question_options.first.value).to eq "Bänke"
      end
    end

    it "leaves the source question unchanged when the copied one is edited" do
      phase = create(:projekt_phase, projekt: source, type: "ProjektPhase::QuestionPhase")
      question = ProjektQuestion.create!(projekt_phase: phase, title: "What is missing?", author: admin)
      option = question.question_options.create!(value: "Benches")

      copied = ProjektQuestion.find_by!(projekt_phase_id: copy_of(source).projekt_phases.sole.id)
      copied.update!(title: "Changed")
      copied.question_options.sole.update!(value: "Changed")

      expect(question.reload.title).to eq "What is missing?"
      expect(option.reload.value).to eq "Benches"
    end

    it "copies the image and the document of a question" do
      phase = create(:projekt_phase, projekt: source, type: "ProjektPhase::QuestionPhase")
      question = ProjektQuestion.create!(projekt_phase: phase, title: "What is missing?", author: admin)
      attach_image_and_document(question)

      copied = ProjektQuestion.find_by!(projekt_phase_id: copy_of(source).projekt_phases.sole.id)

      expect(Image.where(imageable: copied).map(&:title)).to eq ["Plan"]
      expect(Document.where(documentable: copied).map(&:title)).to eq ["Plan"]
      expect(Image.where(imageable: question).count).to eq 1
    end

    it "hangs the questions of a livestream under the copied livestream" do
      allow_any_instance_of(ProjektLivestream).to receive(:fetch_video_details)
      phase = create(:projekt_phase, projekt: source, type: "ProjektPhase::LivestreamPhase")
      livestream = ProjektLivestream.create!(projekt_phase: phase, title: "Council meeting",
                                             url: "https://www.youtube.com/watch?v=abc123")
      question = ProjektQuestion.create!(projekt_phase: phase, projekt_livestream: livestream,
                                         title: "Can you hear us?", author: admin)

      copy = copy_of(source)

      copied_livestream = ProjektLivestream.find_by!(projekt_phase_id: copy.projekt_phases.sole.id)
      expect(copied_livestream).not_to eq livestream
      expect(copied_livestream.projekt_questions.map(&:title)).to eq ["Can you hear us?"]
      expect(question.reload.projekt_livestream).to eq livestream
    end

    describe "the texts of a legislation phase" do
      let(:phase) { ProjektPhase::LegislationPhase.create!(projekt: source).reload }
      let(:process) { phase.legislation_process }
      let!(:draft_version) do
        process.draft_versions.create!(title: "Statute", changelog: "First version", body: "Paragraph 1",
                                       status: "published", final_version: true)
      end

      it "copies them in every language with the settings of the process" do
        process.update!(summary: "What it is about", allegations_phase_enabled: true,
                        allegations_start_date: Date.new(2027, 1, 1),
                        allegations_end_date: Date.new(2027, 2, 1))
        Globalize.with_locale(:de) { draft_version.update!(title: "Satzung", body: "Absatz 1") }
        process.draft_versions.create!(title: "Next statute", body: "Paragraph 2", status: "draft")

        copy = copy_of(source)

        copied = Legislation::Process.where(projekt_phase_id: copy.projekt_phases.sole.id).sole
        expect(copied).to have_attributes(title: copy.name, summary: "What it is about",
                                          allegations_phase_enabled: true,
                                          allegations_end_date: Date.new(2027, 2, 1))
        expect(copied.draft_versions.map(&:title)).to eq ["Statute", "Next statute"]
        expect(copied.draft_versions.first).to have_attributes(
          changelog: "First version", body: "Paragraph 1", status: "published", final_version: true
        )
        expect(copied.draft_versions.last.status).to eq "draft"
        Globalize.with_locale(:de) do
          expect(copied.draft_versions.first).to have_attributes(title: "Satzung", body: "Absatz 1")
        end
      end

      it "leaves the annotations and their comments behind and the source unchanged" do
        annotation = Legislation::Annotation.create!(
          draft_version: draft_version, author: create(:user), text: "Unclear", quote: "Paragraph",
          ranges: [{ "start" => "/p[1]", "startOffset" => 0, "end" => "/p[1]", "endOffset" => 9 }]
        )
        create(:comment, commentable: annotation)

        copied = nil
        expect { copied = copy_of(source).projekt_phases.sole.legislation_process.draft_versions.sole }
          .not_to change { Comment.count }
        copied.update!(body: "Changed")

        expect(copied.annotations).to be_empty
        expect(draft_version.reload.body).to eq "Paragraph 1"
        expect(draft_version.annotations.count).to eq 1
      end

      it "copies the images and documents of the process and of its texts" do
        [process, draft_version].each { |record| attach_image_and_document(record) }

        copied = copy_of(source).projekt_phases.sole.legislation_process

        [copied, copied.draft_versions.sole].each do |record|
          expect(Image.where(imageable: record).map(&:title)).to eq ["Plan"]
          expect(Document.where(documentable: record).map(&:title)).to eq ["Plan"]
        end
      end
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
