require "rails_helper"

describe ProjektImports::PurgeOldImportsJob do
  def import_with(status, age)
    create(:projekt_import).tap do |projekt_import|
      projekt_import.update_columns(status: status, updated_at: age.ago)
    end
  end

  def exists?(projekt_import)
    ProjektImport.exists?(projekt_import.id)
  end

  describe "imports nobody came back to" do
    it "marks an unfinished import abandoned after 14 days" do
      stale = import_with("chatting", 15.days)

      described_class.perform_now

      expect(stale.reload.status).to eq("abandoned")
      expect(stale.updated_at).to be > 1.hour.ago
    end

    it "treats every in-progress status alike" do
      imports = %w[pending extracting processing chatting submitting].map { |status| import_with(status, 15.days) }

      described_class.perform_now

      expect(imports.map { |projekt_import| projekt_import.reload.status }).to all(eq("abandoned"))
    end

    it "leaves an unfinished import younger than 14 days alone" do
      recent = import_with("chatting", 13.days)

      described_class.perform_now

      expect(recent.reload.status).to eq("chatting")
    end

    it "keeps the abandoned import for another sweep instead of destroying it at once" do
      stale = import_with("pending", 40.days)

      described_class.perform_now

      expect(exists?(stale)).to be true
      expect(stale.reload.status).to eq("abandoned")
    end
  end

  describe "finished imports" do
    it "destroys a completed import after 30 days and keeps a younger one" do
      old = import_with("completed", 31.days)
      recent = import_with("completed", 29.days)

      described_class.perform_now

      expect(exists?(old)).to be false
      expect(exists?(recent)).to be true
    end

    it "destroys a failed import after 7 days and keeps a younger one" do
      old = import_with("failed", 8.days)
      recent = import_with("failed", 6.days)

      described_class.perform_now

      expect(exists?(old)).to be false
      expect(exists?(recent)).to be true
    end

    it "destroys an abandoned import after 7 days and keeps a younger one" do
      old = import_with("abandoned", 8.days)
      recent = import_with("abandoned", 6.days)

      described_class.perform_now

      expect(exists?(old)).to be false
      expect(exists?(recent)).to be true
    end

    it "does not apply the failed-import limit to a completed import" do
      completed = import_with("completed", 10.days)

      described_class.perform_now

      expect(exists?(completed)).to be true
    end
  end
end
