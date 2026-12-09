require "rails_helper"
require_relative "support/mail_matrix"

# Guards spec/mail_matrix.yml, the overview of every email the platform sends.
#
# A failure here means the code and the overview no longer agree: an email, a
# place that sends one or a scheduled job was added, moved or removed. Update
# spec/mail_matrix.yml (on a client branch: spec/mail_matrix.client.yml) so it
# says when the email goes out, to whom and under which condition, and name the
# spec that proves it. How a client branch adds, changes and removes rows is
# described in spec/support/mail_matrix.rb.
describe "Mail matrix" do
  let(:scanner) { MailMatrix::Scanner.new }
  let(:matrix) { MailMatrix.load }

  def expect_same(in_code, in_matrix, what)
    message = [
      difference("#{what} found in the code but missing in #{MailMatrix::FILE}", in_code - in_matrix),
      difference("#{what} listed in #{MailMatrix::FILE} but no longer in the code", in_matrix - in_code)
    ].compact

    expect(message).to be_empty, message.join("\n")
  end

  def difference(heading, entries)
    "#{heading}:\n  #{entries.map(&:inspect).join("\n  ")}" if entries.any?
  end

  def name_of(site)
    [site["mail"], site["file"] || site["via"]]
  end

  describe "emails" do
    it "lists every mail method of every mailer" do
      expect_same(scanner.mails, matrix.mail_names, "Mail methods")
    end

    it "gives every mail a block, a summary and a status" do
      incomplete = matrix.mails.reject do |_, entry|
        entry["block"].present? && entry["summary"].present? &&
          MailMatrix::Matrix::STATUSES.include?(entry["status"])
      end

      expect(incomplete.keys).to be_empty
    end
  end

  describe "send sites" do
    it "lists every place that calls a mail method" do
      dynamic_files = scanner.dynamic_sites.map(&:last)
      reached_dynamically = matrix.dynamic_site_mails.select { |_, file| dynamic_files.include?(file) }

      in_code = (scanner.send_sites + reached_dynamically).uniq.sort

      expect_same(in_code, matrix.send_sites, "Send sites [mail, file]")
    end

    it "lists every place that picks the mail method at runtime" do
      expect_same(scanner.dynamic_sites, matrix.dynamic_sites, "Dynamic send sites [mailer, file]")
    end

    it "only lets dynamic sites reach mails that exist" do
      expect(matrix.dynamic_site_mails.map(&:first) - scanner.mails).to be_empty
    end

    it "describes trigger, recipient, condition and timing of every site" do
      incomplete = matrix.sites.reject do |site|
        %w[trigger recipient condition].all? { |key| site[key].present? } &&
          MailMatrix::Matrix::TIMINGS.include?(site["timing"]) &&
          MailMatrix::Matrix::STATUSES.include?(site["status"])
      end

      expect(incomplete.map { |site| name_of(site) }).to be_empty
    end

    it "names the callers of every service, job or library class that sends a mail" do
      details = matrix.sites.filter_map do |site|
        unit = site["file"] && scanner.unit_for(site["file"])
        next unless unit

        callers = scanner.files_naming(unit, except: site["file"])
        next if site["unit"] == unit && site["callers"].to_h.keys.sort == callers

        "#{site["mail"]} in #{site["file"]}: unit #{unit}, callers #{callers}"
      end

      expect(details).to be_empty, "Unit or callers differ from the code:\n  #{details.join("\n  ")}"
    end
  end

  describe "other ways to send" do
    it "lists every file that names a mailer without sending" do
      expect_same(scanner.reference_files, matrix.reference_files, "Files naming a mailer")
    end

    it "lists every deliver call that is not attached to a mailer" do
      expect_same(scanner.indirect_delivery_files, matrix.indirect_delivery_files,
                  "Files with an indirect deliver call")
    end

    it "lists every direct use of the mail transport" do
      expect_same(scanner.raw_transport_files, matrix.raw_transport_files,
                  "Files using the mail transport directly")
    end

    it "pins the sign-in emails Devise sends on its own" do
      expect(matrix.devise_settings).to eq scanner.devise_settings
    end

    it "lists every call that makes Devise send an email" do
      expect_same(scanner.devise_calls.to_a, matrix.devise_calls.to_a, "Devise calls [file, calls]")
    end
  end

  describe "scheduled jobs" do
    it "lists every job in config/schedule.rb and says whether it sends email" do
      expect_same(scanner.scheduled_jobs, matrix.scheduled_jobs, "Scheduled jobs")
      jobs = matrix.data.fetch("scheduled_jobs")
      undecided = jobs.reject { |_, job| [true, false].include?(job["sends_email"]) }

      expect(undecided.keys).to be_empty
    end

    it "names the job of every send site that only a schedule triggers" do
      unnamed = matrix.sites.select { |site| site["timing"] == "scheduled" && site["schedule"].blank? }

      expect(unnamed.map { |site| name_of(site) }).to be_empty
    end

    # A site may send at once and also through a job (an email held back until a later run): it keeps
    # its own timing and names the job under schedule.
    it "links every send site with a schedule to a job that sends email and the other way round" do
      named = matrix.sites.flat_map { |site| Array(site["schedule"]) }.uniq.sort

      expect_same(named, matrix.scheduled_jobs_sending_email, "Scheduled jobs that send email")
    end
  end

  describe "specs" do
    def proves?(path, site)
      path.present? && Rails.root.join(path).file? &&
        Rails.root.join(path).read.match?(/\b#{site["mail"].split("#").last}\b/)
    end

    def missing_spec?(site, key)
      !proves?(site.dig("specs", key), site)
    end

    def active_sites_with_callers
      matrix.sites.select { |site| site["status"] == "active" && site["callers"].present? }
    end

    it "names a spec for every place that triggers a sending service of a module in use" do
      uncovered = active_sites_with_callers.flat_map do |site|
        open = site["callers"].reject do |_, spec|
          MailMatrix::Matrix::CALLER_MARKERS.include?(spec) || proves?(spec, site)
        end

        open.keys.map { |caller| [site["mail"], caller] }
      end

      expect(uncovered).to be_empty, "Callers without a spec that mentions the mail:\n  " \
                                     "#{uncovered.map(&:inspect).join("\n  ")}"
    end

    it "covers at least one trigger of every sending service of a module in use" do
      untriggered = active_sites_with_callers.select do |site|
        site["callers"].values.all? { |spec| MailMatrix::Matrix::CALLER_MARKERS.include?(spec) }
      end

      expect(untriggered.map { |site| [site["mail"], site["file"]] }).to be_empty
    end

    it "names a spec for every send site of a module in use: the email is sent" do
      uncovered = matrix.sites.select { |site| site["status"] == "active" && missing_spec?(site, "sent") }

      expect(uncovered.map { |site| name_of(site) }).to be_empty
    end

    it "names a spec for every conditional send site of a module in use: the email is not sent" do
      uncovered = matrix.sites.select do |site|
        site["status"] == "active" && site["condition"] != "none" && missing_spec?(site, "not_sent")
      end

      expect(uncovered.map { |site| name_of(site) }).to be_empty
    end
  end

  describe "client file" do
    let(:overview) do
      {
        "mails" => {
          "Mailer#welcome" => {
            "summary" => "A new account is greeted.",
            "status" => "active",
            "sites" => [
              { "file" => "app/models/user.rb", "timing" => "immediate" },
              { "file" => "app/controllers/users_controller.rb", "timing" => "immediate" }
            ]
          },
          "Mailer#goodbye" => { "status" => "active", "sites" => [{ "via" => "devise" }] }
        },
        "devise" => {
          "settings" => { "modules" => %w[confirmable trackable], "reconfirmable" => true }
        },
        "scheduled_jobs" => {
          "rake reminders:send" => { "sends_email" => true }
        }
      }
    end

    def matrix_with(client_file)
      MailMatrix::Matrix.new(overview, YAML.safe_load(client_file))
    end

    it "only removes rows that are listed in #{MailMatrix::FILE}" do
      unmatched = matrix.unmatched_removals

      expect(unmatched).to be_empty, "Entries under \"#{MailMatrix::REMOVE_KEY}\" in " \
                                     "#{MailMatrix::CLIENT_FILE} that match nothing:\n  " \
                                     "#{unmatched.map(&:inspect).join("\n  ")}"
    end

    it "adds emails, send sites and scheduled jobs" do
      matrix = matrix_with(<<~YAML)
        mails:
          "Mailer#residence_confirmed":
            status: active
            sites:
              - file: app/services/check.rb
          "Mailer#welcome":
            sites:
              - file: app/services/invite.rb
        scheduled_jobs:
          "rake members:sync":
            sends_email: true
      YAML

      expect(matrix.mail_names).to eq ["Mailer#goodbye", "Mailer#residence_confirmed", "Mailer#welcome"]
      expect(matrix.send_sites).to eq [["Mailer#residence_confirmed", "app/services/check.rb"],
                                       ["Mailer#welcome", "app/controllers/users_controller.rb"],
                                       ["Mailer#welcome", "app/models/user.rb"],
                                       ["Mailer#welcome", "app/services/invite.rb"]]
      expect(matrix.scheduled_jobs).to eq ["rake members:sync", "rake reminders:send"]
      expect(matrix.unmatched_removals).to be_empty
    end

    it "replaces a single value" do
      matrix = matrix_with(<<~YAML)
        mails:
          "Mailer#welcome":
            status: legacy
        devise:
          settings:
            reconfirmable: false
      YAML

      expect(matrix.mails["Mailer#welcome"]).to include("status" => "legacy",
                                                        "summary" => "A new account is greeted.")
      expect(matrix.devise_settings["reconfirmable"]).to be false
    end

    it "removes an email" do
      matrix = matrix_with(<<~YAML)
        remove:
          - [mails, "Mailer#goodbye"]
      YAML

      expect(matrix.mail_names).to eq ["Mailer#welcome"]
      expect(matrix.unmatched_removals).to be_empty
    end

    it "removes one send site of an email and keeps the others" do
      matrix = matrix_with(<<~YAML)
        remove:
          - [mails, "Mailer#welcome", sites, { file: app/controllers/users_controller.rb }]
          - [mails, "Mailer#goodbye", sites, { via: devise }]
      YAML

      expect(matrix.send_sites).to eq [["Mailer#welcome", "app/models/user.rb"]]
      expect(matrix.mail_names).to eq ["Mailer#goodbye", "Mailer#welcome"]
      expect(matrix.unmatched_removals).to be_empty
    end

    it "removes a value of a list and a scheduled job" do
      matrix = matrix_with(<<~YAML)
        remove:
          - [devise, settings, modules, trackable]
          - [scheduled_jobs, "rake reminders:send"]
      YAML

      expect(matrix.devise_settings["modules"]).to eq ["confirmable"]
      expect(matrix.scheduled_jobs).to be_empty
      expect(matrix.unmatched_removals).to be_empty
    end

    it "changes a row when it is removed and listed again" do
      matrix = matrix_with(<<~YAML)
        mails:
          "Mailer#welcome":
            sites:
              - file: app/models/user.rb
                timing: delayed
        remove:
          - [mails, "Mailer#welcome", sites, { file: app/models/user.rb }]
      YAML

      sites = matrix.mails["Mailer#welcome"]["sites"]

      expect(sites).to eq [{ "file" => "app/controllers/users_controller.rb", "timing" => "immediate" },
                           { "file" => "app/models/user.rb", "timing" => "delayed" }]
    end

    it "reports every removal that matches nothing" do
      matrix = matrix_with(<<~YAML)
        remove:
          - [mails, "Mailer#gone"]
          - [mails, "Mailer#welcome", sites, { file: app/models/admin.rb }]
          - [mails, "Mailer#welcome", sites, {}]
          - [mails, "Mailer#welcome", summary, greeted]
          - [devise, settings, modules, lockable]
          - [exports, "rake exports:send"]
      YAML

      expect(matrix.unmatched_removals).to eq [
        ["mails", "Mailer#gone"],
        ["mails", "Mailer#welcome", "sites", { "file" => "app/models/admin.rb" }],
        ["mails", "Mailer#welcome", "sites", {}],
        ["mails", "Mailer#welcome", "summary", "greeted"],
        ["devise", "settings", "modules", "lockable"],
        ["exports", "rake exports:send"]
      ]
      expect(matrix.mail_names).to eq ["Mailer#goodbye", "Mailer#welcome"]
      expect(matrix.data).not_to have_key(MailMatrix::REMOVE_KEY)
    end

    it "does not change what was read from #{MailMatrix::FILE}" do
      matrix_with(<<~YAML)
        remove:
          - [mails, "Mailer#welcome", sites, { file: app/models/user.rb }]
          - [devise, settings, modules, trackable]
      YAML

      expect(overview["mails"]["Mailer#welcome"]["sites"].size).to eq 2
      expect(overview["devise"]["settings"]["modules"]).to eq %w[confirmable trackable]
    end
  end
end
