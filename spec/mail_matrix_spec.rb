require "rails_helper"
require_relative "support/mail_matrix"

# Guards spec/mail_matrix.yml, the overview of every email the platform sends.
#
# A failure here means the code and the overview no longer agree: an email, a
# place that sends one or a scheduled job was added, moved or removed. Update
# spec/mail_matrix.yml (on a client branch: spec/mail_matrix.client.yml) so it
# says when the email goes out, to whom and under which condition, and name the
# spec that proves it.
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
end
