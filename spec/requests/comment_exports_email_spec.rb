require "rails_helper"

# The comment exports of the old backends are prepared in the background and mailed as an
# attachment (file_ready). /adm has no such export, its comment lists of a phase download directly.
describe "Email with a comment export", type: :request do
  include ActiveJob::TestHelper

  let(:admin) { create(:administrator).user }
  let(:projekt_phase) { create(:proposal_phase) }
  let(:proposal) { create(:proposal, projekt_phase: projekt_phase) }
  let!(:comment) { create(:comment, commentable: proposal, body: "Mehr Bänke im Park") }

  around do |example|
    travel_to(Time.zone.local(2026, 3, 4, 9, 30)) { example.run }
  end

  before { Setting["process.proposals"] = true }

  after { FileUtils.rm_f(Dir.glob(Rails.root.join("tmp", "*_comments_2026-03-04-09:30.csv"))) }

  def export(path)
    perform_enqueued_jobs(only: CsvJobs::CommentsJob) { get path }
  end

  describe "all comments in /admin" do
    let(:file_name) { "all_comments_2026-03-04-09:30.csv" }

    it "mails the administrator who asked for it the file" do
      login_as(admin)

      expect { export(admin_comments_path(format: :csv)) }
        .to have_enqueued_mail(Mailer, :file_ready).with(admin, file_name, "tmp/#{file_name}").once

      expect(response).to redirect_to(admin_comments_path)
      expect(File.read(Rails.root.join("tmp", file_name))).to include "Mehr Bänke im Park"
    end

    it "neither exports nor mails for a citizen, who is turned away" do
      login_as(create(:user))

      expect do
        expect { get admin_comments_path(format: :csv) }.to raise_error(ActionController::UnknownFormat)
      end.not_to have_enqueued_job(CsvJobs::CommentsJob)

      expect(enqueued_jobs).to be_empty
    end
  end

  describe "comments on proposals in /admin" do
    let(:file_name) { "proposals_comments_2026-03-04-09:30.csv" }

    it "mails the administrator who asked for it the file" do
      login_as(admin)

      expect { export(comments_admin_proposals_path(format: :csv)) }
        .to have_enqueued_mail(Mailer, :file_ready).with(admin, file_name, "tmp/#{file_name}").once

      expect(response).to redirect_to(admin_proposals_path)
      expect(File.read(Rails.root.join("tmp", file_name))).to include "Mehr Bänke im Park"
    end

    it "neither exports nor mails for a projekt manager, who is turned away" do
      login_as(create(:projekt_manager, :manage_all).user)

      expect do
        expect { get comments_admin_proposals_path(format: :csv) }
          .to raise_error(ActionController::UnknownFormat)
      end.not_to have_enqueued_job(CsvJobs::CommentsJob)

      expect(enqueued_jobs).to be_empty
    end
  end

  describe "comments in /projekt_management" do
    let(:file_name) { "projekt_management_comments_2026-03-04-09:30.csv" }
    let(:manager) { create(:projekt_manager) }

    def export_as_manager
      export(projekt_management_comments_path(format: :csv))
    end

    it "mails the projekt manager who asked for it the comments of the projekts they moderate" do
      create(:projekt_manager_assignment, projekt: projekt_phase.projekt, projekt_manager: manager,
                                          permissions: ["moderate"])
      login_as(manager.user)

      expect { export_as_manager }
        .to have_enqueued_mail(Mailer, :file_ready).with(manager.user, file_name, "tmp/#{file_name}").once

      expect(response).to redirect_to(projekt_management_comments_path)
      expect(File.read(Rails.root.join("tmp", file_name))).to include "Mehr Bänke im Park"
    end

    # pins today's behaviour: a manager who may moderate no projekt still gets a mail, with an empty file
    it "mails a projekt manager without comments to moderate a file without comments" do
      login_as(manager.user)

      expect { export_as_manager }
        .to have_enqueued_mail(Mailer, :file_ready).with(manager.user, file_name, "tmp/#{file_name}")

      expect(File.read(Rails.root.join("tmp", file_name))).not_to include "Mehr Bänke im Park"
    end

    it "neither exports nor mails for a citizen, who does not find the page" do
      login_as(create(:user))

      expect do
        expect { get projekt_management_comments_path(format: :csv) }
          .to raise_error(ActionController::RoutingError)
      end.not_to have_enqueued_job(CsvJobs::CommentsJob)

      expect(enqueued_jobs).to be_empty
    end
  end
end
