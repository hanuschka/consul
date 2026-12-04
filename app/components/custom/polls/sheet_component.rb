# The sheet of a poll page: the shared sheet of the detail pages
# (ResourcePage::SheetComponent, whose template it uses) with the pills of a poll, how
# long it still runs and, on the poll page itself, how many questions it has.
class Polls::SheetComponent < ResourcePage::SheetComponent
  def initialize(resource:, question_count: nil, **options)
    @question_count = question_count
    super(resource: resource, conditions: false, **options)
  end

  def pills
    @pills ||= Polls::PillsComponent.new(poll: resource, question_count: @question_count)
  end

  # A poll is set up by the administration: its page names no author.
  def show_author?
    false
  end
end
