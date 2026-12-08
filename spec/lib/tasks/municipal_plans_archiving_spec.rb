require "rails_helper"

describe "municipal_plans:apply_due_archiving" do
  let(:task) { Rake::Task["municipal_plans:apply_due_archiving"] }
  let(:officer) { create(:municipal_plan_officer) }
  let!(:due) { create(:municipal_plan, :published, responsible: officer, archive_on: Date.current - 1) }
  let!(:later) { create(:municipal_plan, :published, responsible: officer, archive_on: Date.current + 1) }

  before { task.reenable }

  it "archives the Vorhaben that are due and reports how many" do
    set_setting("municipal_plans.auto_archive", true)

    expect { task.invoke }.to output("archived 1 Vorhaben\n").to_stdout

    expect(due.reload).to be_archived
    expect(later.reload).to be_published
  end

  it "archives nothing while the instance has not asked for it" do
    set_setting("municipal_plans.auto_archive", false)

    expect { task.invoke }.to output("archived 0 Vorhaben\n").to_stdout

    expect(due.reload).to be_published
  end
end
