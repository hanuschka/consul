require "rails_helper"

describe "api_request_logs:cleanup" do
  let(:task) { Rake::Task["api_request_logs:cleanup"] }

  before { task.reenable }

  def log_from(time)
    ApiRequestLog.create!(http_method: "GET", request_path: "/api/graphql", created_at: time)
  end

  it "deletes logs older than seven months and keeps the newer ones" do
    old = log_from(7.months.ago - 1.day)
    recent = log_from(7.months.ago + 1.day)
    fresh = log_from(Time.current)

    task.invoke

    expect(ApiRequestLog.where(id: [old.id, recent.id, fresh.id])).to contain_exactly(recent, fresh)
  end
end
