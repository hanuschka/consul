require "rails_helper"

describe "Imports leave the matrix question out" do
  it "does not offer the matrix in the preview of an AI poll import" do
    expect(PollQuestionImport.vote_type_options.map(&:last)).to include("unique")
    expect(PollQuestionImport.vote_type_options.map(&:last)).not_to include("matrix")
  end

  it "turns a requested matrix of a project import into the default vote type" do
    builder = ProjektImports::Builders::PollBuilder.allocate

    expect(builder.send(:vote_type_for, { "vote_type" => "matrix" })).to eq "unique"
    expect(builder.send(:vote_type_for, { "vote_type" => "multiple" })).to eq "multiple"
  end
end
