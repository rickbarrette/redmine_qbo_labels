# Each printer's paper (Administration » Label printers » Paper) as JSON on one line, for scripts outside Redmine,
# e.g. the hosting site collecting every shop's paper:
#   bundle exec rake redmine_qbo_labels:paper RAILS_ENV=production
namespace :redmine_qbo_labels do
  desc 'Prints each label printer\'s paper usage as JSON'
  task paper: :environment do
    puts({ printers: LabelPrinter.sorted.map(&:paper_usage), generated_at: Time.current }.to_json)
  end
end
