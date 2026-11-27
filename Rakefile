# frozen_string_literal: true

require "rake/testtask"

Rake::TestTask.new(:test) do |t|
  t.libs << "forum/lib" << "forum/test"
  t.test_files = FileList["forum/test/*_test.rb"]
end

task default: :test
