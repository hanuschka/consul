namespace :poll_questions do
  desc "Give contexted clones the wording of their template, votes stay (dry run without apply)"
  task :restore_clone_wording, [:mode, :poll_id] => :environment do |_task, args|
    apply = args[:mode] == "apply"
    polls = args[:poll_id].present? ? Poll.where(id: args[:poll_id]) : Poll.all
    changed = 0
    unresolved = 0

    polls.find_each do |poll|
      report = Polls::ContextedCloneWordingRepair.call(poll: poll, apply: apply)
      changed += report.changes.size
      unresolved += report.unresolved.size

      report.changes.each do |change|
        puts "  poll #{poll.id} #{change.record.class.name} ##{change.record.id} #{change.locale} " \
             "#{change.attribute}: #{change.from.inspect} -> #{change.to.inspect}"
      end

      report.unresolved.each do |question|
        puts "  poll #{poll.id} question ##{question.id} left alone: " \
             "its options cannot be matched to the template"
      end
    end

    puts "  #{apply ? "restored" : "would restore"} #{changed} texts, #{unresolved} questions left alone"
  end
end
