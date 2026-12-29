namespace :geocoding do
  desc "Imports the addresses used for the address search and pin addresses from a CSV file"
  task :import_addresses, [:path] => :environment do |_task, args|
    abort "Usage: bin/rails \"geocoding:import_addresses[path/to/file.csv]\"" if args[:path].blank?
    abort "File not found: #{args[:path]}" unless File.exist?(args[:path])

    puts Geocoding::AddressImport.call(args[:path])
  end
end
