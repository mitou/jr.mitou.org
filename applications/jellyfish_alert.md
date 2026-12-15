---
layout: post
title: |
  提案書サンプル &raquo; <br>クラゲアラート - 毒クラゲ漂着監視のためのエッジAIシステム
description: |
  未踏ジュニア採択者の有志が、応募者のために公開している提案書（応募時点でのプロジェクト概要）です。
thumbnail: /assets/img/projects/2024/jellyfish_alert.webp
---

{% assign pj = site.data.projects | where_exp: "pj", "pj.id == 'jellyfish_alert'" | first %}
{% assign translations = site.data.translations %}
{% assign lang         = page.lang | default: 'ja' %}

<p style='padding: 50px 0px 10px;'>{{ page.description }}</p>

<div class='flex'>
  <a class="button" href="/applications#sample">サンプル一覧に戻る</a>
  <a class="button" href="/applications/{{ pj.id }}.pdf">PDF で見る</a>
</div>

{% include render-pdf.html project_id=pj.id %}

<div class='note' style='margin: 30px auto 50px;'><small>上記の提案書の状態から、約半年間の支援を得た結果が下記の<a href='#final'>成果報告会での発表</a>となります。<br><br><img src="/assets/img/schedule_sample.webp" alt="提案書サンプルの状態" loading="lazy"></small></div>

{% if pj.intro %}
## [{{ translations.introMovie[lang] }}](#intro){: .heading-anchor} {#intro}
{% if pj.intro contains '.gif' %}
<img class='top-img' alt='{{ translations.introMovie[lang] }} (Gif)'
     src='/assets/img/projects/{{ pj.year }}/{{ pj.intro }}' loading='lazy'
     style='margin-bottom: 10px; border-radius: 6px;' />
{% else %}
<div class="youtube">
  {% include youtube-embed.html id=pj.intro %}
</div>
<a href="https://youtu.be/{{ pj.intro }}" target="_blank" class="button">{{ translations.watchOnYouTube[lang] }}</a>
{% endif %}
{% endif %}

{% if pj.demo %}
## [{{ translations.demoMovie[lang] }}](#demo){: .heading-anchor} {#demo}
{% if pj.demo contains '.gif' %}
<img class='top-img' alt='{{ translations.demoMovie[lang] }} (Gif)'
     src='/assets/img/projects/{{ pj.year }}/{{ pj.demo }}' loading='lazy'
     style='margin-bottom: 10px; border-radius: 6px;' />
{% else %}
<div class="youtube">
  {% include youtube-embed.html id=pj.demo %}
</div>
<a href="https://youtu.be/{{ pj.demo }}" target="_blank" class="button">{{ translations.watchOnYouTube[lang] }}</a>
{% endif %}
{% endif %}

<h3 id='final' style='margin-top: 60px;'>
   <a href='#final'><i class='fa-solid fa-graduation-cap'></i></a>
   {{ pj.title }}
   <a href='/projects/{{ pj.year }}/{{ pj.id }}'><i class='fa-solid fa-arrow-up-right-from-square'></i></a>
</h3>

<div class="youtube">
  {% include youtube-embed.html id=pj.final start=pj.final_start %}
</div>

<p  style='margin-top: 40px;'>{{ pj.description }}</p>

<div class='flex'>
  <a class="button" href="/applications#sample">サンプル一覧に戻る</a>
  <a class="button" href='https://twitter.com/intent/tweet?text=提案書サンプル%20-%20クラゲアラート - 毒クラゲ漂着監視のためのエッジAIシステム&hashtags=未踏ジュニア&url={{ site.url }}/applications/{{ pj.id }}&lang=ja&related=mitoujr'>ツイートする</a>
</div>

<nav>
  <p class='nav prev'>
    <a href='uminavi' title='UmiNavi — 個人開発者のための水中ドローン向け自己位置推定システム'>
      &larr; 前の提案書
      <br>
      UmiNavi — 個人開発者のための水中ドローン向け自己位...
    </a>
  </p>

  <p class='nav next'>
    <a href='tactica_note' title='TacticaNote - 育成年代の選手の言語化をサポートするサッカーノート'>
      次の提案書 &rarr;
      <br>
      TacticaNote - 育成年代の選手の言語化をサポート...
    </a>
  </p>
</nav>
