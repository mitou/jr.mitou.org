#!/usr/bin/env ruby

require 'yaml'

# 既存のサンプルページを削除する。後で作り直す。
Dir.glob("./applications/*.md"  ).each { File.delete(it) unless it.split('/').last.start_with? 'index.md' }

projects = YAML.load_file("_data/projects.yml", symbolize_names: true)
project_sample_ids = YAML.load_file("_data/applications.yml", symbolize_names: true)
  .select { it[:type] == 'sample' }
  .map    { it[:project_id]       }
project_samples = project_sample_ids.map { |sample_id| projects.find { it[:id] == sample_id } }

project_samples.each_with_index do |project, index|
  sample_path = "./applications/#{project[:id]}.md"
  sample_page = <<~PROJECT_SAMPLE_PAGE
    ---
    layout: post
    title: |
      提案書サンプル &raquo; <br>#{project[:title]}
    description: |
      未踏ジュニア採択者の有志が、応募者のために公開している提案書（応募時点でのプロジェクト概要）です。
    thumbnail: /assets/img/projects/#{project[:year]}/#{project[:id]}.webp
    ---

    {% include sample-page.html id='#{project[:id]}' %}
  PROJECT_SAMPLE_PAGE

  #puts sample_page
  #binding.irb; exit
  File.write(sample_path, sample_page) # + "\n" + page_shared_contents

  puts("Upsert: #{sample_path}")
end

puts ''
