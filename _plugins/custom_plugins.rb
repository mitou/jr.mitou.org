# 未踏ジュニアの Web サイトをビルドするために開発したカスタムプラグイン。
# https://jekyllrb.com/docs/plugins/

module Jekyll
  # 環境変数を自動で読み込むプラグイン。
  # https://gist.github.com/nicolashery/5756478
  class EnvironmentVariables < Generator
    def generate(site)
      site.config['env'] = {}
      site.config['env']['JEKYLL_ENV'] = ENV['JEKYLL_ENV'] || 'development'
      # 他の環境変数は、ここで `site.config` に追加する...
    end
  end

  # 最新の統計を OGP の meta タグに表示するためのプラグイン。
  # 参考: https://github.com/gemfarmer/jekyll-liquify
  module LiquifyFilter
    def liquify(input)
      if input.is_a? String
        Liquid::Template.parse(input).render(@context)
      else
        input
      end
    end
  end
end

# LiquifyFilter モジュールを Jekyll のテンプレートに登録する
Liquid::Template.register_filter(Jekyll::LiquifyFilter)

# 前後の帯（_includes/prev-next-nav.html）に渡す前後の id を、並びから求めるフィルタ。
# 先頭の前は末尾、末尾の次は先頭。並びに無い id はビルドを止める（黙って別のページを指さないため）。
#   {% assign prev_id = ids | prev_of: pj.id %}
#   {% assign next_id = ids | next_of: pj.id %}
module PrevNextFilter
  def prev_of(ids, id) = ids.rotate(index_in(ids, id) - 1).first
  def next_of(ids, id) = ids.rotate(index_in(ids, id) + 1).first

  private

  def index_in(ids, id)
    ids.index(id) or raise ArgumentError, "#{id.inspect} が並びにありません"
  end
end
Liquid::Template.register_filter(PrevNextFilter)

# 技術的な詳細と理由は PR の説明を参照
# https://github.com/mitou/jr.mitou.org/pull/239
module Reading
  class Generator < Jekyll::Generator
    priority :low
    safe true

    def generate(site)
      # /index.md のような一般のページ向け
      json_pages = site.pages
        .select { |page| page.url.end_with?('.json') && !page.url.start_with?('/assets/') }
        .map    { |page|
        {
          'to_json' => page.url,
          'to_html' => page.url.delete_suffix('.json')
        }
      }

      # /projects/YYYY/project_name.json のようなプロジェクトページ向け
      json_posts = site.collections.flat_map do |_name, collection|
        collection.docs
          .select { |doc| doc.url && doc.url.end_with?('.json') }
          .map    { |doc|
          {
            'to_json' => doc.url,
            'to_html' => doc.url.delete_suffix('.json')
          }
        }
      end

      apis = (json_pages + json_posts).sort_by { |api| api['to_json'] }
      site.data['apis'] = apis

      # /apis ページでは、件数の多いプロジェクト別 API をパターンと例だけで示す
      site.data['api_pages']    = json_pages.sort_by { |api| api['to_json'] }
      site.data['api_patterns'] = json_posts
        .sort_by  { |api| api['to_json'] }
        .group_by { |api| api['to_json'].sub(%r{/\d{4}/[^/]+\.json\z}, '/{YYYY}/{project_id}.json') }
        .map      { |pattern, list| { 'pattern' => pattern, 'count' => list.size, 'example' => list.last } }
    end
  end
end

# 個別ページ /projects/2026/harmonic_seam の URL から末尾を消して開く /projects/2026/ を、
# 年度の一覧ページ /projects/2026 へ転送する。転送ページは jekyll-redirect-from が作るので、
# それより先に動くよう priority を上げる（jekyll-redirect-from の Generator は既定の :normal）。
module ProjectYearTrailingSlash
  class Generator < Jekyll::Generator
    priority :high
    safe true

    def generate(site)
      site.pages.each do |page|
        next unless page.path.match?(%r{\Aprojects/\d{4}\.md\z})

        page.data['redirect_from'] = Array(page.data['redirect_from']) + ["/projects/#{page.basename}/"]
      end
    end
  end

  # 英語版は年度の一覧ページを持たず、/english/projects/#2026 に年度ごとの見出しがある。
  # 個別ページ /english/projects/2026/omochi のある年度だけ、/english/projects/2026/ からそこへ転送する。
  # 足した転送ページを jekyll-redirect-from が読み直さないよう、それより後に動かす。
  class EnglishGenerator < Jekyll::Generator
    priority :low
    safe true

    def generate(site)
      years = site.posts.docs.filter_map { |post| post.url[%r{\A/english/projects/(\d{4})/}, 1] }.uniq
      years.each do |year|
        site.pages << JekyllRedirectFrom::RedirectPage.from_paths(site, "/english/projects/#{year}/", "/english/projects/##{year}")
      end
    end
  end
end
