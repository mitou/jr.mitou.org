# テストを足すときは、次の 'Custom Tests' の節を参照 ;)
# https://github.com/gjtorikian/html-proofer#custom-tests

require 'json'
require 'yaml'
require 'uri'

# `rake test` は _config.yml でビルドするので、_site 内の絶対 URL はその `url` で始まる。
SITE_URL = YAML.load_file('_config.yml').fetch('url') # => 'https://jr.mitou.org'

class CustomChecks < ::HTMLProofer::Check
  BASE_PATH = '_site'

  # JSON API で空の値を許すフィールド。データ側で意図的に空にしているものだけを書く。
  BLANK_ALLOWED = [
    :affiliation, # 所属を持たないメンターがいる (/mentors.json と /projects*.json の mentor)
  ]

  def run
    current_filename = @runner.current_filename
    puts "\tchecking ... " + current_filename.delete_prefix('_site').split('.').first

    check_meta_tags
    check_nav_titles
    check_nav_neighbors
    check_json_apis      if valid_and_equal_to?(BASE_PATH + '/apis.html')
    check_deadlines      if valid_and_equal_to?(BASE_PATH + '/guideline.html')
    check_stats_rates    if valid_and_equal_to?(BASE_PATH + '/stats.html')
    check_yaml_data      if valid_and_equal_to?(BASE_PATH + '/projects/index.html')
    check_yearly_jsons   if valid_and_equal_to?(BASE_PATH + '/projects/index.html')
    check_navi_text      if valid_and_equal_to?(BASE_PATH + '/projects/2024/qwet.html')
    check_app_order      if valid_and_equal_to?(BASE_PATH + '/applications/abecobe.html')
    check_thumbnails     if valid_and_equal_to?(BASE_PATH + '/projects/showcase.html')
    check_search_results if valid_and_equal_to?(BASE_PATH + '/projects/search.html')
    check_english_stats  if valid_and_equal_to?(BASE_PATH + '/english/stats.html')
    check_english_top_rate if valid_and_equal_to?(BASE_PATH + '/english/index.html')
    check_final_order    if valid_and_equal_to?(BASE_PATH + '/final.html')
    check_sitemap        if valid_and_equal_to?(BASE_PATH + '/index.html')
  end

  def valid_and_equal_to?(filename)
    # MEMO: 同じエラーを複数回報告することがあるが、コードをシンプルで明快に保つためこうしている。
    if not File.exist?(filename)
      add_failure("No such page found: #{filename}")
      return false
    end

    @runner.current_filename == filename ? true : false
  end

  # 検索エンジンに読んでほしい本文の無いファイルが sitemap.xml に載っていないかチェックする。
  # 載っていると、Search Console がソフト 404 などとして報告する。
  def check_sitemap
    locs = File.read(BASE_PATH + '/sitemap.xml').scan(%r{<loc>(.*?)</loc>}).flatten
    add_failure('sitemap.xml has no top page') if not locs.include?(SITE_URL + '/')

    locs.grep(%r{(\.json|/google\h+\.html|/404\.html)\z}).each do |loc|
      add_failure("Non-content file in sitemap.xml: #{loc}")
    end
  end

  # meta タグがデータを正しく描画しているかチェックする
  # 例: https://jr.mitou.org/stats
  def check_meta_tags
    @html.css('head > meta').each do |node|
      if node.attribute('content') &&
         node.attribute('content').value.include?('site.data')

        add_failure("Failed to render Jekyll data: #{node.attribute('content')}")
      end
    end
  end

  # https://jr.mitou.org/apis.json から JSON API の URL を取得し、
  # すべてが正しい JSON を返すかチェックする。
  # NOTE: /apis の HTML はプロジェクト別 API をパターンだけで示すため、全件を持つ apis.json を使う。
  def check_json_apis
    JSON.load_file(BASE_PATH + '/apis.json').each do |api|
      json_path = api['to_json_url'].delete_prefix(SITE_URL)
      # 例: => /projects.json

      # NOTE: 壊れた JSON を下で再度読むと例外が非同期タスク内で握りつぶされ、テストが成功扱いになる
      next add_failure("Invalid JSON format: #{json_path}") if not valid_json?(BASE_PATH + json_path)

      # JSON が正しければ、その中の列をチェックする。
      # 配列の JSON と配列でない JSON の両方を扱う:
      # - ハッシュの配列の例: https://jr.mitou.org/projects/2025.json
      # - 単一のハッシュの例: https://jr.mitou.org/projects/2025/uminavi.json
      json      = JSON.load_file(BASE_PATH + json_path, symbolize_names: true)
      responses = Array(json)

      # 空の値は、データに無いフィールドをテンプレートが読んでいるか、データの入れ忘れの可能性が高い。
      # NOTE: Liquid は "{{ x }}" の中で nil を "" と出力するので、null だけでなく空文字も検査する。
      blank_keys(json).uniq.each do |key|
        add_failure("Blank value: #{key} (#{json_path}). 意図的な空なら BLANK_ALLOWED に追加してください")
      end

      responses.map{ |item| item[:thumbnail] if item.is_a?(Hash) }.compact.each do |thumbnail|
        # NOTE: `rake test` は `bundle exec jekyll build` を使う (--config の上書きなし) ため、
        #       `site.url` は常に 'https://jr.mitou.org' で、サムネイルは絶対 URL で格納される。
        #       File.exist? でチェックできるよう、ドメインを BASE_PATH に置き換えて
        #       ローカルのファイルパスにする。
        thumbnail.gsub!(SITE_URL, BASE_PATH)

        add_failure(
          <<~ERROR_MESSAGE
            No such thumbnail: #{thumbnail}
            \s API Endpoint: #{BASE_PATH + json_path}
          ERROR_MESSAGE
        ) if not File.exist? thumbnail
      end
    end
  end

  # ネストした値も含めて、空の値を持つキーを 'mentor.name' のような形で返す。
  def blank_keys(value, path = [])
    case value
    when Hash  then value.flat_map { |key, child| blank_keys(child, path + [key]) }
    when Array then value.flat_map { |child| blank_keys(child, path) }
    else
      blank = value.nil? || value == ''
      blank && !BLANK_ALLOWED.include?(path.last) ? [path.join('.')] : []
    end
  end

  # 年度別のプロジェクト一覧 (/projects/YYYY) に、JSON 版 (/projects/YYYY.json) があるかチェックする。
  # 新年度は projects/YYYY.json をコピーして作るため、作り忘れると JSON API だけが抜ける。
  def check_yearly_jsons
    Dir.glob(BASE_PATH + '/projects/[0-9][0-9][0-9][0-9].html').each do |html|
      json = html.delete_suffix('.html') + '.json'
      add_failure("No yearly JSON API: #{json.delete_prefix(BASE_PATH)}") if not File.exist? json
    end
  end

  def valid_json?(filename)
    JSON.load_file(filename)
    true
  rescue JSON::ParserError, TypeError => e
    false
  end

  # 選考スケジュールが時系列順になっているかチェックする:
  # 例: https://github.com/mitou/jr.mitou.org/pull/180
  def check_deadlines
    this_year     = Date.today.year
    prev_text     = ''
    prev_deadline = "#{this_year}-01-23"
    this_deadline = "#{this_year}-01-24"

    # Fetch heading nodes like "1. プロジェクトの計画を立てる"
    @html.search('h3').select{|n| n.text.start_with?(/\d\./)}.each do |node|
      month_and_day = node.children.last.text.scan(/\d+月\d+日/).last
      next if month_and_day.nil? # 〆切の無い heading は省略

      # 〆切のある heading の日付（後半の終端日）が時間軸に沿っているかチェックする
      # 例: "3. 応募フォームから提案書をアップロードする （2024年4月6日 23:59まで）"
      # 例: "6. 追加インタビュー期間 （2024年5月14日〜5月27日）"
      this_deadline = "#{this_year}-%02d-%02d" % month_and_day.scan(/\d+/)
      add_failure(
        <<~ERROR_MESSAGE
          This deadline would be inconsistent with previous one:
            \s prev_deadline: #{prev_text}
            \s this_deadline: #{node.text}
        ERROR_MESSAGE
      ) if prev_deadline > this_deadline
      prev_deadline = this_deadline
      prev_text     = node.text
    end
  end

  # クリエータ／プロジェクトの YAML データをチェックし、壊れていれば CI を落とす
  # 例: https://github.com/mitou/jr.mitou.org/pull/206
  #
  # 各クリエータは、ちょうど 1 つのプロジェクトに属する。これを双方向に検査する:
  # - projects.yml: `creator_ids` のすべての ID が creators.yml に存在し、
  #   各クリエータを参照するプロジェクトは 1 つだけである。
  # - creators.yml: クリエータ ID が重複せず、`project_id` が指すプロジェクトの
  #   `creator_ids` にそのクリエータが含まれている。
  #   (例: プロジェクトの改名後に `project_id` が古い ID のまま残っている)
  def check_yaml_data
    projects    = YAML.load_file("_data/projects.yml", symbolize_names: true)
    creators    = YAML.load_file("_data/creators.yml", symbolize_names: true)
    creator_ids = creators.map{ |creator| creator[:id] }
    referred    = projects.flat_map{ |project| project[:creator_ids].to_a }.tally

    # 前後の帯（_includes/prev-next-nav.html）は id で題名を引くので、id は年度をまたいでも重ねない
    projects.map{ |project| project[:id] }.tally.select{ |_, count| count > 1 }.each_key do |project_id|
      add_failure("Duplicated project ID in _data/projects.yml: #{project_id}")
    end

    creator_ids.tally.select{ |_, count| count > 1 }.each_key do |creator_id|
      add_failure("Duplicated creator ID in _data/creators.yml: #{creator_id}")
    end

    projects.each do |project|
      missing_ids = project[:creator_ids].to_a - creator_ids
      add_failure(
        <<~ERROR_MESSAGE
          The following creator ID is NOT found in _data/creators.yml
            \s Project ID: #{project[:id]}
            \s Creator ID: #{missing_ids}
        ERROR_MESSAGE
      ) unless missing_ids.empty?
    end

    creators.each do |creator|
      count = referred.fetch(creator[:id], 0)
      add_failure(
        <<~ERROR_MESSAGE
          The following creator is referred to by #{count} projects (must be 1) in _data/projects.yml
            \s Creator ID: #{creator[:id]}
        ERROR_MESSAGE
      ) unless count == 1

      project = projects.find{ |pj| pj[:id] == creator[:project_id] }
      add_failure(
        <<~ERROR_MESSAGE
          The following creator's project_id does NOT match creator_ids in _data/projects.yml
            \s Creator ID: #{creator[:id]}
            \s Project ID: #{creator[:project_id]}
        ERROR_MESSAGE
      ) unless project && project[:creator_ids].to_a.include?(creator[:id])
    end
  end

  # _data/stats.yml の倍率・採択率・認定率が、件数から計算した値を正しく丸めた値かチェックする。
  # 比率は有効数字 3 桁で書く（10 以上なら小数第 1 位、10 未満なら小数第 2 位）。
  def check_stats_rates
    YAML.load_file("_data/stats.yml", symbolize_names: true).each do |stat|
      rates = {
        competition_rate: [stat[:applications], stat[:projects]],
        acceptance_rate:  [stat[:projects] * 100, stat[:applications]],
        spc_rate:         [stat[:spc].to_i * 100, stat[:creators]],
      }
      rates.each do |key, (numerator, denominator)|
        next if stat[key].nil?

        expected = numerator.fdiv(denominator)
        expected = expected.round(expected < 10 ? 2 : 1)
        add_failure(
          <<~ERROR_MESSAGE
            Unmatched #{key} in _data/stats.yml
              \s Year:  #{stat[:year]}
              \s Value: #{stat[key]} (expected: #{expected})
          ERROR_MESSAGE
        ) unless stat[key] == expected
      end
    end
  end

  # 前後の帯（_includes/prev-next-nav.html）の題名が空になっていないかチェックする。
  # 部品は id で _data/projects.yml から題名を引くので、id が無い・英語の題名が無いと、黙って空の帯になる。
  def check_nav_titles
    @html.css('nav > p.prev > a, nav > p.next > a').each do |link|
      title = link.at_css('br')&.xpath('following-sibling::node()')&.text.to_s.strip
      add_failure("Blank title in prev/next nav: #{link['href']}") if title.empty? || link['title'].to_s.strip.empty?
    end
  end

  # 採択プロジェクトと提案書サンプルの全ページで、前後の帯のリンク先が、データの並びの前後と一致するかチェックする。
  # 並びは _data/projects.yml の同じ年度の順と、_data/applications.yml の type: sample の順（先頭の前は末尾、末尾の次は先頭）。
  # 部品は前後をビルドの時に求めるので、求め方が壊れても帯は黙って別のページを指す。
  def check_nav_neighbors
    path = @runner.current_filename
    if (m = path.match(%r{\A_site(?:/english)?/projects/(\d+)/([^/]+)\.html\z}))
      id, ids = m[2], self.class.project_ids_by_year[m[1].to_i]
    elsif (m = path.match(%r{\A_site/applications/([^/]+)\.html\z}))
      id, ids = m[1], self.class.sample_ids
    end
    return unless ids&.include?(id)

    index = ids.index(id)
    { 'prev' => ids.rotate(index - 1).first, 'next' => ids.rotate(index + 1).first }.each do |side, expected|
      hrefs = @html.css("nav > p.#{side} > a").map { it['href'] }
      add_failure("No #{side} link in nav: #{path}") if hrefs.empty?
      hrefs.reject { it == expected }.each do |href|
        add_failure("Wrong #{side} link in nav: #{path} links to #{href}, expected #{expected}")
      end
    end
  end

  def self.project_ids_by_year
    @project_ids_by_year ||= YAML.load_file('_data/projects.yml', symbolize_names: true)
      .group_by { it[:year] }.transform_values { |projects| projects.map { it[:id] } }
  end

  def self.sample_ids
    @sample_ids ||= YAML.load_file('_data/applications.yml', symbolize_names: true)
      .select { it[:type] == 'sample' }.map { it[:project_id] }
  end

  # 各 PJ ページのナビゲーションの文字列が文字化けしていないかチェックする
  # 対象とするサンプルの PJ ページ: https://jr.mitou.org/projects/2024/qwet
  def check_navi_text
    projects   = YAML.load_file("_data/projects.yml", symbolize_names: true).select { |project| project[:year] == 2024 }
    prev_text  = @html.css('nav > p.prev').text.strip.lines.last.strip[0..-4]
    next_text  = @html.css('nav > p.next').text.strip.lines.last.strip[0..-4]
    prev_title = projects[-1][:title]
    next_title = projects[ 1][:title]

    add_failure("Unmatched nav text and title:\n\t#{prev_text}\n\t#{prev_title}") unless prev_title.start_with? prev_text
    add_failure("Unmatched nav text and title:\n\t#{next_text}\n\t#{next_title}") unless next_title.start_with? next_text
  end

  # 英語版の統計ページで、採択率 (acceptance rate) に倍率 (competition_rate) を出していないかチェックする
  def check_english_stats
    rate = YAML.load_file("_data/stats.yml", symbolize_names: true).first[:acceptance_rate]
    text = "acceptance rate of #{rate}%"
    description = @html.at_css('head > meta[name="description"]')['content']

    add_failure("Unmatched acceptance rate in description: #{text}") unless description.include? text
    add_failure("Unmatched acceptance rate in body: #{text}")        unless @html.text.include?(text)
  end

  # 英語版のトップページで、採択率の範囲が直近 3 年度の最小〜最大になっているかチェックする
  def check_english_top_rate
    rates = YAML.load_file("_data/stats.yml", symbolize_names: true).first(3).map { it[:acceptance_rate] }
    text  = "Acceptance rate in the last 3 years: #{rates.min}-#{rates.max}%"

    add_failure("Unmatched acceptance rate in /english: #{text}") unless @html.text.include?(text)
  end

  # /projects.json のサムネイルのパスが、すべて実在するファイルかチェックする
  def check_thumbnails
    JSON.load_file(BASE_PATH + '/projects.json', symbolize_names: true).each do |project|
      # NOTE: `rake test` は `bundle exec jekyll build` を使う (--config の上書きなし) ため、
      #       `site.url` は常に 'https://jr.mitou.org' で、サムネイルは絶対 URL で格納される。
      #       File.exist? でチェックできるよう、ドメインを BASE_PATH に置き換えて
      #       ローカルのファイルパスにする。
      thumbnail = project[:thumbnail].gsub(SITE_URL, BASE_PATH)
      add_failure(
        <<~ERROR_MESSAGE
          No such thumbnail: #{thumbnail}
            \s Project: #{project[:permalink]}
        ERROR_MESSAGE
      ) unless File.exist?(thumbnail)
    end
  end

  # 提案書サンプルのページに、正しい Next/Prev のナビゲーションリンクがあるかチェックする。
  # ナビゲーションリンクは次のページと同じ順序になるべき: https://jr.mitou.org/applications/#sample
  def check_app_order
    sample_ids = YAML.load_file("_data/applications.yml", symbolize_names: true)
      .select { |application| application[:type] == 'sample' }
      .map    { |application| application[:project_id] }.reverse

    current_id = sample_ids.first # => 1 つ目の提案書サンプル (abecobe)
    prev_id    = @html.css('nav > p.prev > a[href]')[0].attribute_nodes[0].value
    next_id    = @html.css('nav > p.next > a[href]')[0].attribute_nodes[0].value

    add_failure(
      <<~ERROR_MESSAGE
        The 1st sample application (#{sample_ids[0]}) should have following nav links:
          \s current_id: #{current_id}

          \s prev_id: #{prev_id}
          \s correct: #{sample_ids[1]}

          \s next_id: #{next_id}
          \s correct: #{sample_ids[-1]}
      ERROR_MESSAGE
    ) unless sample_ids[1] == prev_id and sample_ids[-1] == next_id
  end

  # https://jr.mitou.org/final のタイムテーブルの発表順が、
  # 同じページのプロジェクト一覧 (#projects) の並び順と一致するかチェックする。
  # タイムテーブルを載せていない時期 (発表順の決定前・成果報告会の後) はチェックしない。
  # NOTE: final-timetable.html は存在しないプロジェクト ID (タイポ等) を黙って飛ばすため、
  #       相対的な順序だけでなくリスト全体が一致するかを比べる。
  #       リンクは個別ページ (/projects/2026/xxx) とページ内 (#xxx) のどちらの形もある。
  def check_final_order
    return if @html.at_css('h2#timetable').nil?

    pitch_ids   = @html.css('li.final-timetable > a[href]').map { |node| node['href'].split(%r{[/#]}).last }
    project_ids = @html.css('div.projects > div.project').map { |node| node['id'] }

    add_failure(
      <<~ERROR_MESSAGE
        The order of pitches in /final#timetable should be the same as /final#projects
          \s timetable: #{pitch_ids.join(', ')}
          \s projects:  #{project_ids.join(', ')}
      ERROR_MESSAGE
    ) unless pitch_ids == project_ids
  end

  # ?q=Web で検索したときに、無関係なプロジェクト UmiNavi が出ないことをチェックする。
  #
  # 2 つのアサーション:
  # 1. 全フィールドを検索する (修正前の壊れた挙動) と UmiNavi が出る。
  #    バグが起きる状況がデータ上まだ存在することを確認する。
  #    これが失敗したらメンターのプロフィールが変わったので、このテストを更新する。
  # 2. searchTerms のフィールドだけを検索する (修正後の挙動) と UmiNavi が出ない。
  #    回帰防止: searchTerms のロジックが元に戻ったり壊れたりすると失敗する。
  def check_search_results
    query    = 'Web'
    projects = JSON.load_file(BASE_PATH + '/projects.json', symbolize_names: true)

    # 1. 全フィールドの検索 (修正前の壊れた挙動を再現)
    all_field_results = projects.select do |project|
      project.any? { |_k, v| v.to_s.downcase.include?(query.downcase) }
    end
    add_failure(
      "Expected UmiNavi to appear when searching ALL fields for '?q=#{query}' " \
      "(mentor profile should contain '#{query}'). Update this test if mentor data changed."
    ) unless all_field_results.any? { |p| p[:id] == 'uminavi' }

    # 2. searchTerms に絞った検索 (修正後の挙動を再現)
    restricted_results = projects.select do |project|
      fields = [
        project[:title],
        project[:description],
        project[:year],
        project.dig(:mentor, :name_last),
        Array(project[:creators]).join(' ')
      ]
      fields.any? { |v| v.to_s.downcase.include?(query.downcase) }
    end
    add_failure(
      "Search for '?q=#{query}' should NOT return UmiNavi when using searchTerms"
    ) if restricted_results.any? { |p| p[:id] == 'uminavi' }
  end
end

# HTML-Proofer のカスタムチェック
class TrailingSlash < HTMLProofer::Check
  def run
    @html.css('a').each do |node|
      href = node['href']
      next if href.nil? || href.empty?

      # 外部リンクを除外（httpで始まるものをスキップ）
      next if href.start_with?('http://', 'https://')

      # アンカーがある場合はパス部分のみを取得、ない場合はhref全体
      base_path = href.include?('#') ? href.split('#').first : href

      # base_pathが空の場合（例：#anchorのみ）はスキップ
      next if base_path.nil? || base_path.empty?

      # trailing slashで終わる内部リンクをチェック
      next unless base_path.end_with?('/')

      # ルートパス（/）は除外
      next if base_path == '/'

      # 絶対パスの場合は _site からの相対パスに変換
      file_path = if base_path.start_with?('/')
                    File.join('_site', base_path, 'index.html')
                  else
                    # 相対パスの場合は現在のファイルからの相対位置を計算
                    current_dir = File.dirname(@path)
                    File.join(current_dir, base_path, 'index.html')
                  end

      # ファイルが存在しない場合はエラー
      unless File.exist?(file_path)
        add_failure("Link with trailing slash '#{href}' points to non-existent path (expected: #{file_path})", line: node.line)
      end
    end
  end
end

# 個別ページ /projects/2026/harmonic_seam の URL から末尾の harmonic_seam を消すと /projects/2026/ を開くことになる。
# その年度の一覧ページが末尾 / の URL でも開けるか (_site/projects/2026/index.html があるか) を検査する。
# 英語の /english/projects/2026/omochi も同じ。
class ProjectYearIndex < HTMLProofer::Check
  @@reported = {}

  def run
    dir = @runner.current_filename.to_s[%r{\A_site/((?:english/)?projects/\d{4})/[^/]+\.html\z}, 1]
    return if dir.nil? || @@reported[dir]

    index = File.join('_site', dir, 'index.html')
    return if File.exist?(index)

    @@reported[dir] = true
    add_failure("/#{dir}/ が 404 になります (#{index} がありません)")
  end
end

# HTML-Proofer は `<meta itemprop="thumbnailUrl">` (構造化データ) の画像 URL をチェックしない。
class VideoThumbnails < HTMLProofer::Check
  def run
    @html.css('meta[itemprop="thumbnailUrl"]').each do |node|
      url = node['content']
      next unless url.start_with?("#{SITE_URL}/")

      file_path = File.join('_site', url.delete_prefix(SITE_URL))
      add_failure("No such video thumbnail: #{url}", line: node.line) unless File.exist?(file_path)
    end
  end
end

# 成果報告会の当日は /final の front matter で live_autoplay: true にして自動再生する。
# ブラウザはミュートしていない自動再生を止めるので autoplay と mute は必ず一緒に付け、
# 部品（_includes/youtube-embed.html）を使う他のページには自動再生を出さない。
class YouTubeAutoplay < HTMLProofer::Check
  def run
    @html.css('iframe[src*="youtube.com/embed"]').each do |node|
      src = node['src']
      next unless src.include?('autoplay=1')

      add_failure("YouTube autoplay without mute=1: #{src}", line: node.line) unless src.include?('mute=1')
      add_failure("YouTube autoplay outside /final: #{src}", line: node.line) unless @runner.current_filename == '_site/final.html'
    end
  end
end

# 埋め込みの開始秒（start=）と、同じ動画を開く「YouTube で見る」のリンクの開始秒（t=）をそろえる。
# 2026 年の /final で埋め込みにだけ start を足し、リンクが動画の先頭（待機画面）を開いていた。
class YouTubeStartTime < HTMLProofer::Check
  def run
    starts = {}
    @html.css('iframe[src*="youtube.com/embed/"]').each do |node|
      uri = URI(node['src'])
      id  = uri.path.delete_prefix('/embed/')
      next if id == 'videoseries'

      starts[id] = URI.decode_www_form(uri.query.to_s).to_h['start'].to_i
    end

    @html.css('a[href^="https://youtu.be/"]').each do |node|
      uri = URI(node['href'])
      id  = uri.path.delete_prefix('/')
      next unless starts.key?(id)

      t = URI.decode_www_form(uri.query.to_s).to_h['t'].to_i
      next if t == starts[id]

      add_failure("Unmatched YouTube start time: embed start=#{starts[id]} but link #{node['href']}", line: node.line)
    end
  end
end

# 英語のプロジェクトページでは、マウスを乗せた時や画像の代わりに出る文（title・alt 属性）も英語にする。
# 表示する題名だけ英語にして、「Prev / Next」の title とメニューの alt が日本語のままだった。
class EnglishAttributes < HTMLProofer::Check
  JAPANESE = /[\p{Hiragana}\p{Katakana}\p{Han}]/

  def run
    return unless @runner.current_filename.start_with?('_site/english/projects/')
    # 旧 URL から移すだけのページ（redirect_from。_layouts/redirect.html）は読まれないので見ない
    return if @html.css('script').any? { |s| s.text.include?('window.location.replace(') }

    @html.css('[title], [alt]').each do |node|
      %w[title alt].each do |name|
        next unless node[name].to_s.match?(JAPANESE)

        add_failure("Japanese #{name} on an English page: #{node[name]}", line: node.line)
      end
    end
  end
end
