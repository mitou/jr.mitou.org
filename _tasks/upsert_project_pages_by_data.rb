#!/usr/bin/env ruby

require 'yaml'

# 既存の日本語／英語ページを削除し、作り直す
Dir.glob("./_posts/*.md"        ).each { |filename| File.delete(filename) }
Dir.glob("./_posts/english/*.md").each { |filename| File.delete(filename) }

class Hash
  def has_english?; self.has_key? :title_en; end
end

projects = YAML.load_file("_data/projects.yml", symbolize_names: true)
projects.each_with_index do |project, index|
  #binding.irb; exit
  # 特定のプロジェクトを調べる・デバッグするとき
  #next unless project[:year] == 2017

  # ナビゲーション用の前後のプロジェクトのデータ
  this_year_projects = projects.select{|pj| pj[:year] == project[:year] }
  project_index = this_year_projects.index(project)
  prev_project  = this_year_projects.rotate(project_index - 1).first
  next_project  = this_year_projects.rotate(project_index + 1).first

  # 公開後に既存の PJ 名を変えたらリダイレクトする
  redirect_base    = "/projects/#{project[:year]}"
  redirect_from_ja = project[:redirect_from] ? "redirect_from:         #{redirect_base}/#{project[:redirect_from]}" : ""
  redirect_from_en = project[:redirect_from] ? "redirect_from: /english#{redirect_base}/#{project[:redirect_from]}" : ""

  # projects.yml から日本語／英語のプロジェクトページを生成する
  project[:thumbnail] ||= if File.exist?("./assets/img/projects/#{project[:year]}/#{project[:id]}.webp")
                            "#{project[:id]}.webp"
                          else
                            "../tbu.webp"
                          end
  path_ja = "./_posts/#{project[:year]}-09-01-#{project[:id]}.md"
  page_ja = <<~JA_PROJECT_FRONTMATTER
    ---
    layout: post
    title: |
      #{project[:title]}
    description: |
      #{project[:description].chomp.gsub("\n", "\n  ")}
    permalink: /projects/#{project[:year]}/#{project[:id]}
    thumbnail: /assets/img/projects/#{project[:year]}/#{project[:thumbnail]}
    twitter_card: summary_large_image
    #{redirect_from_ja}
    ---
  JA_PROJECT_FRONTMATTER

  path_en = "./_posts/english/#{project[:year]}-09-01-#{project[:id]}.md"
  page_en = <<~EN_PROJECT_FRONTMATTER
    ---
    lang: en
    layout: post
    title: |
      #{project[:title_en]}
    description: |
      #{project[:description_en].to_s.chomp.gsub("\n", "\n  ")}
    permalink: /english/projects/#{project[:year]}/#{project[:id]}
    thumbnail: /assets/img/projects/#{project[:year]}/#{project[:thumbnail]}
    twitter_card: summary_large_image
    #{redirect_from_en}
    ---
  EN_PROJECT_FRONTMATTER

  # 本文は日本語と英語で共通の部品 _includes/project-page.html に置き、各ページからは id と前後の id だけを渡す
  page_shared_contents = "{% include project-page.html id='#{project[:id]}' prev='#{prev_project[:id]}' next='#{next_project[:id]}' %}\n"

  #binding.irb; exit
  File.write(path_ja, page_ja + "\n" + page_shared_contents)
  File.write(path_en, page_en + "\n" + page_shared_contents) if project.has_english?

  # テストで SCHEMA_DATA_TYPE を検証できるよう、日本語／英語の *.json ページを追加する
  File.write path_ja.gsub(".md", ".json"), <<~PROJECT_JSON_JA
    ---
    permalink: /projects/#{project[:year]}/#{project[:id]}.json
    thumbnail: /assets/img/projects/#{project[:year]}/#{project[:thumbnail]}
    ---

    {% include project-json-ld.json project_id="#{project[:id]}" %}
  PROJECT_JSON_JA

  File.write path_en.gsub(".md", ".json"), <<~PROJECT_JSON_EN if project.has_english?
    ---
    lang: en
    permalink: /english/projects/#{project[:year]}/#{project[:id]}.json
    thumbnail: /assets/img/projects/#{project[:year]}/#{project[:thumbnail]}
    ---

    {% include project-json-ld.json project_id="#{project[:id]}" %}
  PROJECT_JSON_EN

  project.has_english? ?
    puts("Upsert (JA/EN): #{path_ja}") :
    puts("Upsert (JA):    #{path_ja}")
end
