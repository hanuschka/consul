require "rails_helper"

describe "config/schedule.rb" do
  let(:schedule) { File.read(Rails.root.join("config/schedule.rb")) }
  let(:active_lines) { schedule.lines.reject { |line| line.strip.start_with?("#") } }
  let(:rake_names) do
    active_lines.filter_map { |line| line[/\A\s*rake\s+"(?:-s\s+)?([\w:]+)"/, 1] }
  end
  let(:runner_calls) do
    active_lines.filter_map { |line| line.match(/\A\s*runner\s+"([A-Z][\w:]*)\.(\w+)/)&.captures }
  end

  it "schedules rake tasks and runner calls" do
    expect(rake_names).to include("municipal_plans:apply_due_archiving", "stats:generate", "votes:reset_hot_score")
    expect(runner_calls).to include(["ProjektImports::PurgeOldImportsJob", "perform_later"])
  end

  it "names only rake tasks that exist" do
    missing = (rake_names - ["sitemap:refresh"]).reject { |name| Rake::Task.task_defined?(name) }

    expect(missing).to be_empty
  end

  it "has sitemap:refresh from the sitemap_generator gem" do
    expect(rake_names).to include("sitemap:refresh")
    expect(Rake::Task.task_defined?("sitemap:refresh")).to be true
  end

  it "names only constants that exist and answer the scheduled method" do
    unknown = runner_calls.reject do |constant_name, method_name|
      constant_name.safe_constantize.respond_to?(method_name)
    end

    expect(unknown).to be_empty
  end
end
