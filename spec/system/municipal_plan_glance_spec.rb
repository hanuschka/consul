require "rails_helper"

describe "Auf einen Blick on the page of a plan", type: :system do
  before { Setting["process.municipal_plans"] = "active" }

  # The round tile belongs to the sign in front of a term. The sign of an explanation stands
  # in the value of a line and keeps its own plain form.
  it "gives the round tile to the sign of a fact only, not to the sign of an explanation" do
    plan = create(:municipal_plan, :published, formal_participation: true)

    visit municipal_plan_path(plan)

    sizes = page.evaluate_script(<<~JS)
      (function() {
        var line = document.querySelector(".sidebar .dt-detail-facts--list li:has(rich-tooltip)");
        var look = function(sign) {
          var style = getComputedStyle(sign);
          return { width: Math.round(sign.getBoundingClientRect().width), round: style.borderRadius === "50%" };
        };

        return { fact: look(line.querySelector(":scope > i")), explanation: look(line.querySelector("rich-tooltip i")) };
      })()
    JS

    expect(sizes["fact"]).to eq("width" => 22, "round" => true)
    expect(sizes["explanation"]["round"]).to be false
    expect(sizes["explanation"]["width"]).to be < 22
  end
end
