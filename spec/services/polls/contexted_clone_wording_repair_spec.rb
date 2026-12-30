require "rails_helper"

describe Polls::ContextedCloneWordingRepair do
  let(:poll) { create(:poll) }
  let(:source) { create(:poll_question, poll: poll) }
  let(:bundle) do
    create(:poll_question, :bundle, poll: poll, title: "About this school",
                                    contextualize_by_poll_question_id: source.id)
  end
  let(:matrix) { create(:poll_question, :matrix, poll: poll, parent_question: bundle, title: "How is it?") }
  let(:clone) { bundle.contexted_clones.reload.sole }
  let(:matrix_clone) { clone.nested_questions.sole }

  before do
    create(:poll_question_answer, question: source, title: "Primary school")
    Polls::MatrixBuilder.new(matrix, rows: "Way there\nPlayground", answers: "good\nfair\npoor",
                                     vote_type: "unique").call
    bundle.reload.regenerate_contexted_clones
  end

  def alter(record, title)
    record.translations.find_by!(locale: "en").update_columns(title: title)
  end

  def answer_clone(title)
    matrix_clone.question_answers.find { |answer| answer.title == title }
  end

  def vote(answer, row: matrix_clone.rows.first)
    matrix_clone.find_or_initialize_user_answer(create(:user), answer, row: row).tap(&:save!)
  end

  def titles(records)
    records.reload.map(&:title)
  end

  def repair(apply: true)
    described_class.call(poll: poll.reload, apply: apply)
  end

  it "restores question, sub-question, rows and answers and keeps the votes" do
    fair_vote = vote(answer_clone("fair"))
    alter(clone, "On this school")
    alter(matrix_clone, "What is it like?")
    alter(matrix_clone.rows.first, "Path there")
    alter(answer_clone("fair"), "just")
    fair_vote.update_columns(answer: "just")

    report = repair

    expect(report.unresolved).to be_empty
    expect(clone.reload.title).to eq "About this school"
    expect(matrix_clone.reload.title).to eq "How is it?"
    expect(titles(matrix_clone.rows)).to eq ["Way there", "Playground"]
    expect(titles(matrix_clone.question_answers)).to eq %w[good fair poor]
    expect(fair_vote.reload.answer).to eq "fair"
    expect(fair_vote.question_answer).to eq matrix_clone.question_answers.second
  end

  it "only reports what it would change unless told to apply it" do
    alter(answer_clone("fair"), "just")

    report = repair(apply: false)

    expect(report.changes.map { |change| [change.locale.to_s, change.attribute, change.from, change.to] })
      .to eq [["en", :title, "just", "fair"]]
    expect(titles(matrix_clone.question_answers)).to eq %w[good just poor]
  end

  it "leaves a vote cast in another language with the title it was cast on" do
    foreign_vote = vote(answer_clone("fair"))
    foreign_vote.update_columns(answer: "mittel")
    alter(answer_clone("fair"), "just")

    repair

    expect(foreign_vote.reload.answer).to eq "mittel"
  end

  it "recognises an answer by a title it still shares in another language" do
    matrix.question_answers.each_with_index do |answer, index|
      [answer, matrix_clone.question_answers[index]].each do |record|
        Globalize.with_locale(:de) { record.update!(title: "Stufe #{index}") }
      end
    end
    vote(answer_clone("fair"))
    matrix.question_answers.first.update_column(:given_order, 9)
    alter(answer_clone("good"), "okay")
    alter(answer_clone("fair"), "just")

    expect(repair.unresolved).to be_empty
    expect(titles(matrix_clone.question_answers)).to eq %w[good fair poor]
  end

  context "when the options cannot be told apart" do
    before do
      matrix.question_answers.first.update_column(:given_order, 9)
      alter(answer_clone("good"), "okay")
      alter(answer_clone("fair"), "just")
    end

    it "leaves a question with votes alone and lists it" do
      vote(answer_clone("poor"))

      report = repair

      expect(report.unresolved).to eq [clone]
      expect(report.changes).to be_empty
      expect(titles(matrix_clone.question_answers)).to eq %w[okay just poor]
    end
  end

  it "leaves a clone alone whose template has gained an answer since" do
    vote(answer_clone("poor"))
    create(:poll_question_answer, question: matrix, title: "no idea")

    expect(repair.unresolved).to eq [clone]
  end

  it "does not have the restored wording translated" do
    allow(Deepl).to receive(:configured?).and_return(true)
    allow_any_instance_of(RemoteTranslation).to receive(:enqueue_remote_translation)
    RemoteTranslation.delete_all
    alter(answer_clone("fair"), "just")

    repair

    expect(RemoteTranslation.all).to be_empty
  end

  describe "poll_questions:restore_clone_wording" do
    let(:task) { Rake::Task["poll_questions:restore_clone_wording"] }

    before do
      task.reenable
      alter(answer_clone("fair"), "just")
    end

    it "is a dry run by default" do
      expect { task.invoke }
        .to output(/"just" -> "fair"\n  would restore 1 texts, 0 questions left alone/).to_stdout
      expect(titles(matrix_clone.question_answers)).to eq %w[good just poor]
    end

    it "writes with apply" do
      expect { task.invoke("apply") }.to output(/restored 1 texts/).to_stdout
      expect(titles(matrix_clone.question_answers)).to eq %w[good fair poor]
    end
  end
end
