require "rails_helper"

describe "Phase exports in /adm", type: :request do
  let(:author) { create(:user, username: "erika", email: "erika@example.org") }

  def sign_in_with(*permissions, projekt:)
    manager = create(:projekt_manager)
    create(:projekt_manager_assignment, *permissions, projekt: projekt, projekt_manager: manager)
    login_as(manager.user)
  end

  describe "proposals and their comments" do
    let(:projekt_phase) { create(:proposal_phase) }
    let(:projekt) { projekt_phase.projekt }
    let!(:proposal) do
      create(:proposal, projekt_phase: projekt_phase, author: author, title: "Mehr Bänke im Park")
    end
    let!(:comment) { create(:comment, commentable: proposal, user: author, body: "Gute Idee") }

    def export_proposals
      get proposals_adm_projekts_phase_path(projekt_phase, format: :csv)
    end

    def export_comments
      get comments_adm_projekts_phase_path(projekt_phase, format: :csv)
    end

    context "projekt manager who may moderate the projekt" do
      before { sign_in_with(:moderate, projekt: projekt) }

      it "downloads the proposals with the username of the author, without the email address" do
        export_proposals

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq "text/csv"
        expect(response.body).to include "Mehr Bänke im Park"
        expect(response.body).to include "erika"
        expect(response.body).not_to include "erika@example.org"
      end

      it "downloads the comments with the email address of the author" do
        export_comments

        expect(response).to have_http_status(:ok)
        expect(response.media_type).to eq "text/csv"
        expect(response.body).to include "Gute Idee"
        expect(response.body).to include "erika@example.org"
      end
    end

    context "projekt manager of another projekt" do
      before { sign_in_with(:manage, projekt: create(:projekt)) }

      it "is refused the proposals" do
        export_proposals

        expect(response).to redirect_to(root_path)
        expect(response.body).not_to include "Mehr Bänke im Park"
      end

      it "is refused the comments" do
        export_comments

        expect(response).to redirect_to(root_path)
        expect(response.body).not_to include "erika@example.org"
      end
    end

    context "citizen" do
      before { login_as(create(:user)) }

      it "is refused the comments" do
        export_comments

        expect(response).to redirect_to(root_path)
        expect(response.body).not_to include "erika@example.org"
      end
    end
  end

  describe "formular answers" do
    let(:projekt_phase) { create(:formular_phase) }
    let(:projekt) { projekt_phase.projekt }
    let(:formular) { projekt_phase.formular }

    before do
      field = formular.formular_fields.create!(name: "Anliegen", kind: "string")
      formular.formular_answers.create!(answers: { field.key => "Bitte um Rückruf" },
                                        submitter: author, original_submitter_email: "erika@example.org")
    end

    def export_answers
      get formular_answers_adm_projekts_phase_path(projekt_phase, format: :csv)
    end

    it "gives a projekt manager who manages the projekt the answers with the email address of the sender" do
      sign_in_with(:manage, projekt: projekt)

      export_answers

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/csv"
      expect(response.body).to include "Bitte um Rückruf"
      expect(response.body).to include "erika@example.org"
    end

    it "is refused to a projekt manager who may only moderate the projekt" do
      sign_in_with(:moderate, projekt: projekt)

      export_answers

      expect(response).to redirect_to(root_path)
      expect(response.body).not_to include "erika@example.org"
    end

    it "is refused to a projekt manager of another projekt" do
      sign_in_with(:manage, projekt: create(:projekt))

      export_answers

      expect(response).to redirect_to(root_path)
      expect(response.body).not_to include "erika@example.org"
    end
  end
end
