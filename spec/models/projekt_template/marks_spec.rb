require "rails_helper"

describe ProjektTemplate::Marks do
  let(:template) { ProjektTemplate.find("kommunale_waermeplanung") }
  let(:schedule) do
    ProjektTemplate::Schedule.new(
      template: template, starts_on: Date.new(2027, 3, 1), ends_on: Date.new(2027, 6, 30)
    )
  end
  let(:marks) { ProjektTemplate::Marks.new(schedule: schedule, placeholders: { "Gemeinde" => "Au" }) }

  it "fills in values and leaves open places as they are" do
    text = "[Gemeinde] mit [Planungsbüro] bis {{survey.end}}"

    expect(marks.fill(text)).to eq "Au mit [Planungsbüro] bis #{schedule.value("survey.end")}"
  end

  it "puts the marks back into an edited text" do
    original = "[Gemeinde] fragt bis {{survey.end}}"
    edited = "Bis #{schedule.value("survey.end")} fragt Au alle"

    expect(marks.restore(edited, original: original)).to eq "Bis {{survey.end}} fragt [Gemeinde] alle"
  end

  it "does not mistake a part of a word for a value" do
    expect(marks.restore("Auto in Au", original: "[Gemeinde]")).to eq "Auto in [Gemeinde]"
  end
end
