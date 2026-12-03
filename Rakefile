# frozen_string_literal: true

require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "forum/lib" << "github/lib" << "shared/lib"
  t.test_files = FileList["forum/test/*_test.rb", "github/test/*_test.rb", "shared/test/*_test.rb"]
end

task default: :test
