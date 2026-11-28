# frozen_string_literal: true

require "rails_helper"

RSpec.describe PoolTranslationsController do
  let(:admin) { create(:admin_user) }
  let(:source_post) { create(:post) }
  let(:pool) { CurrentUser.scoped(admin) { create(:pool, post_ids: [source_post.id]) } }
  let(:localized_title) { "Frisky Ferals — Вражда между братом и близняшками" }
  let(:translation) { PoolTranslation.create!(pool: pool, creator: admin, language: "ru", translated_name: localized_title) }
  let(:image) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/sample.png"), "image/png") }

  after do
    PoolTranslationPage.find_each { |page| FileUtils.rm_f(page.image_path) }
  end

  it "keeps test uploads separate from development files and explains a missing image" do
    sign_in_as admin
    page = translation.pages.create!(post: source_post, image: image)
    expect(page.image_path.to_s).to include("/storage/translations/test/pool/")
    FileUtils.rm_f(page.image_path)

    get translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("The translated image file is missing", "post-language-select")
    expect(response.parsed_body.at_css("#image-container img#image")).to be_nil

    get pool_translation_page_image_path(page)
    expect(response).to have_http_status(:not_found)
  end

  it "does not create a language version without a translated page" do
    sign_in_as admin
    get new_pool_translation_path(pool_id: pool.id)
    expect(response.body).to include("Upload first page and create draft")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{pool_path(pool)}']").text).to eq("Original Pool")
    expect(response.body).to include("v_pool-translations_new")
    expect(response.parsed_body.at_css("input#pool_translation_language_search[type='search']")).to be_present
    expect(response.parsed_body.at_css("ul#pool-language-suggestions[role='listbox']")).to be_present
    expect(response.parsed_body.at_css("select#pool_translation_language option[value='RU']").text).to include("Russian")
    expect(response.parsed_body.at_css("#pool_translation_language")["data-text-tags"]).to include("russian_text")
    expect(response.parsed_body.at_css("input#pool_translation_translated_name[maxlength='250']")).to be_present
    expect(response.parsed_body.at_css("#translation-text-tag").text).to include("Choose a language")
    expect(response.parsed_body.css(".translation-page-link").size).to eq(1)
    expect(response.parsed_body.at_css("#translation-original-preview")).to be_present
    expect(response.parsed_body.at_css("#translation-original-link[target='_blank'][rel='noopener noreferrer']")).to be_present
    expect(response.parsed_body.at_css("#translation-original-tags .translation-tag-page")).to be_present
    expect(response.parsed_body.at_css("#translation-archive-input")).to be_present
    expect(response.parsed_body.at_css("#translation-batch-input[multiple]")).to be_present
    expect(response.parsed_body.at_css("#translation-archive-save")).to be_present
    expect(response.body.index('class="translation-compare"')).to be < response.body.index('class="translation-page-list"')
    expect(response.body).not_to include("Two-letter language code")
    expect(pool.pool_translations.count).to eq(0)

    post pool_translations_path, params: { pool_translation: { pool_id: pool.id, language: "RU" }, post_id: source_post.id }
    expect(response).to have_http_status(:unprocessable_content)
    expect(pool.pool_translations.count).to eq(0)
    expect(Post.count).to eq(1)

    get edit_pool_path(pool)
    expect(response.body).to include("Language versions", "No language versions yet.")
    get pool_path(pool)
    expect(response.body).to include("pool-language-select", "Add language version…")
    expect(response.body).not_to include("RU · Draft")
    get post_path(source_post, pool_id: pool.id)
    expect(response.body).not_to include("pool-language-select")
    expect(response.body).not_to include("post-language-select")
    get pools_path
    expect(response.body).not_to include("Russian (русский) draft")

    sign_in_as User.anonymous
    get pool_path(pool)
    expect(response.body).not_to include("RU · Draft", "post-language-select")
    get pools_path
    expect(response.body).not_to include("Russian (русский) draft")

    get translated_pool_path(pool_id: pool.id, language: "RU")
    expect(response).to have_http_status(:not_found)
    get translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id)
    expect(response).to have_http_status(:not_found)
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:not_found)
  end

  it "creates a draft together with its first translated page" do
    sign_in_as admin
    original_pool_id = pool.id
    original_post = source_post.reload.attributes.slice("updated_at", "tag_string", "rating", "md5", "pool_ids")
    original_post_ids = pool.post_ids
    post pool_translations_path, params: { pool_translation: { pool_id: original_pool_id, language: "ru", translated_name: "  #{localized_title}  " }, post_id: source_post.id, image: image }
    version = pool.pool_translations.sole

    expect(response).to redirect_to(manage_pool_translation_path(version))
    expect(version.language).to eq("RU")
    expect(version.translated_name).to eq(localized_title)
    expect(version.pages.pluck(:post_id)).to eq([source_post.id])
    expect(Post.count).to eq(1)
    expect(source_post.reload.attributes.slice("updated_at", "tag_string", "rating", "md5", "pool_ids")).to eq(original_post)
    expect(pool.reload.post_ids).to eq(original_post_ids)

    get edit_pool_path(pool)
    expect(response.body).to include("Russian (русский)", "Draft · 1/1 pages", manage_pool_translation_path(version))
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Draft preview")
  end

  it "requires a translated comic title before publication and lets its creator save one" do
    member = create(:user)
    sign_in_as member
    post pool_translations_path, params: { pool_translation: { pool_id: pool.id, language: "RU" }, post_id: source_post.id, image: image }
    version = pool.pool_translations.sole
    expect(version.translated_name).to be_nil

    get manage_pool_translation_path(version)
    expect(response.parsed_body.at_css("input#pool_translation_translated_name")).to be_present
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{manage_pool_translation_path(version)}']").text).to eq("Manage translation")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{pool_path(pool)}']").text).to eq("Original Pool")
    patch update_title_pool_translation_path(version), params: { pool_translation: { translated_name: localized_title } }
    expect(response).to redirect_to(manage_pool_translation_path(version))
    expect(version.reload.display_name).to eq(localized_title)

    sign_in_as create(:user)
    patch update_title_pool_translation_path(version), params: { pool_translation: { translated_name: "Wrong title" } }
    expect(response).to have_http_status(:not_found)
    expect(version.reload.translated_name).to eq(localized_title)

    sign_in_as admin
    patch update_title_pool_translation_path(version), params: { pool_translation: { translated_name: "" } }
    expect(version.reload.translated_name).to eq("")
    post publish_pool_translation_path(version), params: { permission_reference: "Artist approved", permission_confirmed: "1" }
    expect(version.reload).not_to be_published
    expect(response).to redirect_to(manage_pool_translation_path(version))

    patch update_title_pool_translation_path(version), params: { pool_translation: { translated_name: localized_title } }
    post publish_pool_translation_path(version), params: { permission_reference: "Artist approved", permission_confirmed: "1" }
    expect(version.reload).to be_published
    sign_in_as member
    get manage_pool_translation_path(version)
    expect(response.parsed_body.at_css("input#pool_translation_translated_name")).to be_present
    patch update_title_pool_translation_path(version), params: { pool_translation: { translated_name: "Changed after publication" } }
    expect(response).to redirect_to(manage_pool_translation_path(version))
    expect(version.reload.translated_name).to eq("Changed after publication")
    expect(pool.reload.pretty_name).not_to eq("Changed after publication")
  end

  it "creates a draft through JSON so a reviewed ZIP can upload its remaining pages" do
    sign_in_as admin
    post pool_translations_path,
         params: { pool_translation: { pool_id: pool.id, language: "RU" }, post_id: source_post.id, image: image },
         headers: { "ACCEPT" => "application/json" }

    expect(response).to have_http_status(:ok)
    version = pool.pool_translations.sole
    expect(response.parsed_body["manage_url"]).to eq(manage_pool_translation_path(version))
    expect(response.parsed_body["add_page_url"]).to eq(add_page_pool_translation_path(version))
    expect(response.parsed_body["image_url"]).to eq(pool_translation_page_image_path(version.pages.sole))
  end

  it "lets a member create and manage their own draft while keeping it private" do
    member = create(:user)
    second_post = CurrentUser.scoped(admin) { create(:post) }
    CurrentUser.scoped(admin) { pool.update!(post_ids: [source_post.id, second_post.id]) }
    sign_in_as member

    get edit_pool_path(pool)
    expect(response.body).to include("Add language version", new_pool_translation_path(pool_id: pool.id))
    get pool_path(pool)
    expect(response.body).to include(new_pool_translation_path(pool_id: pool.id))
    get new_pool_translation_path(pool_id: pool.id)
    expect(response).to have_http_status(:ok)

    post pool_translations_path, params: { pool_translation: { pool_id: pool.id, language: "RU" }, post_id: source_post.id, image: image }
    version = pool.pool_translations.sole
    expect(response).to redirect_to(manage_pool_translation_path(version))
    expect(version.creator_id).to eq(member.id)

    get manage_pool_translation_path(version)
    expect(response.body).to include("Translation draft", "Only staff can publish")
    expect(response.body).to include("v_pool-translations_manage")
    expect(response.body).not_to include("Publish language version")
    post add_page_pool_translation_path(version), params: { post_id: second_post.id, image: image }
    expect(version.pages.pluck(:post_id)).to contain_exactly(source_post.id, second_post.id)
    get pool_translation_page_image_path(version.pages.find_by!(post_id: source_post.id))
    expect(response).to have_http_status(:ok)
    get post_path(source_post, pool_id: pool.id)
    expect(response.body).to include("Russian (русский)", "(draft)", "post-language-select")
    get translated_pool_path(pool_id: pool.id, language: "RU")
    expect(response.body).to include("Draft preview")
    post publish_pool_translation_path(version), params: { permission_reference: "Test", permission_confirmed: "1" }
    expect(version.reload).not_to be_published

    sign_in_as create(:user)
    get post_path(source_post, pool_id: pool.id)
    expect(response.body).not_to include("post-language-select")
    get manage_pool_translation_path(version)
    expect(response).to have_http_status(:not_found)
    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }
    expect(response).to have_http_status(:not_found)
    get pool_translation_page_image_path(version.pages.find_by!(post_id: source_post.id))
    expect(response).to have_http_status(:not_found)
    get translated_pool_path(pool_id: pool.id, language: "RU")
    expect(response).to have_http_status(:not_found)
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:not_found)

    sign_in_as admin
    get manage_pool_translation_path(version)
    expect(response.body).to include("Publish language version")
  end

  it "publishes a complete version with distinct Pool and Post suffix URLs" do
    admin.update!(show_post_statistics: true)
    sign_in_as admin
    version = translation
    source_post.update_columns(source: "https://example.com/original-page")
    get manage_pool_translation_path(version)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Page 1 of 1", "Original · Post ##{source_post.id}", "Translation · Post ##{source_post.id}-RU")
    expect(response.body).to include("translation-dropzone", "Permission is confirmed once for this Pool translation")
    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }
    expect(response).to redirect_to(manage_pool_translation_path(version, post_id: source_post.id))
    expect(version.pages.count).to eq(1)

    get pool_path(pool)
    expect(response.body).to include("Russian (русский) · Draft (1/1)")
    expect(response.parsed_body.at_css("#posts .posts-container .thm-translation")).to be_nil
    get post_path(source_post, pool_id: pool.id)
    expect(response.parsed_body.at_css("#ptbr-wrapper #post-language-select")).to be_present
    expect(response.parsed_body.at_css(".pool-nav .pool-translation-drawer summary[aria-label='Show Pool languages']")).to be_present
    expect(response.parsed_body.at_css(".pool-nav .pool-language-select option[selected]").text).to eq("Original")
    expect(response.body).to include("Russian (русский)", "(draft)")

    sign_in_as create(:user)
    get post_path(source_post, pool_id: pool.id)
    expect(response.body).not_to include("post-language-select")
    get translated_pool_path(pool_id: pool.id, language: "RU")
    expect(response).to have_http_status(:not_found)
    sign_in_as admin

    post publish_pool_translation_path(version), params: { permission_reference: "Artist consent recorded for this local test", permission_confirmed: "1" }
    expect(version.reload).to be_published
    expect(Post.count).to eq(1)

    get pool_path(pool)
    original_card = response.parsed_body.at_css("#posts .posts-container article.thumbnail")
    expect(original_card.at_css(".thm-translation img[src='/images/translate-white.svg']")).to be_present
    get translated_pool_path(pool_id: pool.id, language: "RU")
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css(".pool-show-heading h2").text.squish).to eq("#{pool.pretty_category}: #{localized_title}")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{pool_path(pool)}']").text).to eq("Original Pool")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{translated_pool_path(pool_id: pool.id, language: "RU")}']").text).to eq("Translated Pool")
    expect(response.parsed_body.at_css("title").text).to include(localized_title)
    expect(pool.reload.pretty_name).not_to eq(localized_title)
    card = response.parsed_body.at_css("#posts .posts-container article.thumbnail")
    expect(card).to be_present
    expect(card["data-id"]).to eq(source_post.id.to_s)
    expect(card["data-rating"]).to eq(source_post.rating)
    expect(card["data-score"]).to eq(source_post.score.to_s)
    expect(card["data-fav-count"]).to eq(source_post.fav_count.to_s)
    expect(card["data-comment-count"]).to eq(source_post.comment_count.to_s)
    expect(card["data-is-favorited"]).to eq(original_card["data-is-favorited"])
    expect(card["class"]).to eq(original_card["class"])
    expect(card.at_css(".thm-desc").to_html).to eq(original_card.at_css(".thm-desc").to_html)
    expect(card.at_css(".thm-link")["href"]).to eq(translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id))
    expect(card.at_css(".thm-link picture img")["src"]).to eq(pool_translation_page_image_path(version.pages.sole))
    expect(card.at_css(".thm-desc .thm-score")).to be_present
    expect(card.at_css(".thm-desc .thm-favorites")).to be_present
    expect(card.at_css(".thm-desc .thm-comments")).to be_present
    expect(card.at_css(".thm-desc .thm-rating").text).to eq(source_post.rating.upcase)
    expect(card.at_css(".thm-translation[aria-label='Translation available']")).to be_present
    expect(response.parsed_body.at_css("#pool-language-selector-#{pool.id} option[selected]").text).to eq("Russian (русский)")
    get translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css(".pool-nav .nav-name a").text).to include(localized_title)
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{post_path(source_post, pool_id: pool.id)}']").text).to eq("Original Post")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{translated_pool_path(pool_id: pool.id, language: "RU")}']").text).to eq("Translated Pool")
    expect(response.parsed_body.at_css("#post-information .post-sidebar-grid").text).to include(localized_title)
    expect(response.parsed_body.at_css(".post-display .sidebar #post-information")).to be_present
    expect(response.parsed_body.at_css("#post-information .source-links").text).to include("Original Source:")
    expect(response.parsed_body.at_css("#post-information .source-link a[href='https://example.com/original-page']")).to be_present
    expect(response.parsed_body.at_css("#post-information .post-sidebar-value.no-overflow").text).to eq(Digest::MD5.file(image.path).hexdigest)
    expect(response.parsed_body.at_css("#sidebar-score").text).to include(source_post.score.to_s)
    expect(response.parsed_body.at_css("#sidebar-favcount").text).to include(source_post.fav_count.to_s)
    expect(response.parsed_body.at_css("#post-options").text).to include("Download translation", "Open original Post")
    expect(response.parsed_body.at_css("#post-options").text).not_to include("Add to pool", "Edit")
    expect(response.parsed_body.at_css("#post-history a[href*='post_id']")).to be_present
    expect(response.parsed_body.at_css("#post-related-images")).to be_present
    expect(response.parsed_body.css(".post-display .search .search-controls button").map { |button| button["id"] }).to eq(
      %w[toggle-fullscreen advanced-search-open layout-settings-open]
    )
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{posts_path}']").text).to eq("Listing")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{new_upload_path}']").text).to eq("Upload")
    expect(response.parsed_body.at_css(".pool-nav .nav-name img.pool-translation-icon[src='/images/translate-white.svg']")).to be_present
    expect(response.parsed_body.at_css(".post-display .content #image-container img#image[src*='/pool_translation_pages/']")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar #post-language-select")).to be_present
    expect(response.parsed_body.at_css("#translation-image-resize-selector option[value='fit']")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar a[download]")).to be_present
    expect(response.parsed_body.at_css("#post-data[data-encoding='base64']")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar .ptbr-vote[data-score='#{source_post.score}']")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar .ptbr-favorite-button")).to be_present
    if PostSets::Recommended.available_for?(source_post, :artist) || PostSets::Recommended.available_for?(source_post, :tags)
      expect(response.parsed_body.at_css("#post-recommendations #post-recommendations-tabs")).to be_present
    end
    expect(response.parsed_body.at_css("#comments .comments-for-post[data-post-id='#{source_post.id}']")).to be_present
    expect(response.parsed_body.at_css("#comments .new-comment a.expand-comment-response")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar #post-edit-link")).to be_nil
    expect(response.parsed_body.at_css(".translation-toolbar .add-to-pool")).to be_nil
    expect(response.body).to include("v_pool-translations_post")
    expect(response.body).not_to include("Compare original and translation")
    expect(response.parsed_body.at_css(".translation-toolbar #post-language-select option[selected]").text).to include("Russian (русский)")
    expect(response.parsed_body.at_css(".pool-nav .pool-translation-drawer summary[aria-label='Show Pool languages']")).to be_present
    expect(response.parsed_body.at_css(".pool-nav .pool-language-select option[selected]").text).to eq("Russian (русский)")
    expect(response.parsed_body.at_css(".pool-nav .pool-language-select option[selected]")["value"]).to eq(
      response.parsed_body.at_css(".translation-toolbar #post-language-select option[selected]")["value"]
    )
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css(".post-display .content #image-container img#image[src*='/pool_translation_pages/']")).to be_present
    get pool_translation_page_image_path(version.pages.first)
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")

    get pool_path(pool)
    expect(response.body).to include("pool-language-select", translated_pool_path(pool_id: pool.id, language: "RU"))
    get pools_path
    expect(response.body).to include("pool-language-badge is-published")
    get post_path(source_post, pool_id: pool.id)
    expect(response.parsed_body.at_css("#ptbr-wrapper #post-language-select")).to be_present
    expect(response.body).to include(translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id))

    get post_path(source_post)
    expect(response.parsed_body.at_css(".pool-nav .pool-translation-drawer summary")).to be_present
    expect(response.parsed_body.at_css("#ptbr-wrapper #post-language-select option[value='#{translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id)}']")).to be_present

    post unpublish_pool_translation_path(version)
    get pool_path(pool)
    expect(response.parsed_body.at_css("#posts .posts-container .thm-translation")).to be_nil
    sign_in_as User.anonymous
    get translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id)
    expect(response).to have_http_status(:not_found)
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:not_found)
    get pool_translation_page_image_path(version.pages.first)
    expect(response).to have_http_status(:not_found)
  end

  it "shows the selected text language as translation metadata without changing source tags" do
    sign_in_as admin
    CurrentUser.scoped(admin) { source_post.update!(tag_string: "#{source_post.tag_string} english_text") }
    version = translation
    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }
    post publish_pool_translation_path(version), params: { permission_reference: "Local test permission", permission_confirmed: "1" }

    get translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id)
    tags = response.parsed_body.at_css(".translation-version-tags")
    expect(tags.at_css(".translation-virtual-tag")["data-name"]).to eq("russian_text")
    expect(tags.css(".tag-list-item").map { |item| item["data-name"] }).not_to include("english_text")
    expect(tags.at_css(".tag-artist.tag-list-item")).to be_present
    expect(tags.at_css(".tag-general.tag-list-item")).to be_present
    expect(source_post.reload.tag_string).to include("english_text")
    expect(Tag.find_by!(name: "english_text").category).to eq(TagCategory::MAPPING["general"])
    expect(Post.count).to eq(1)
  end

  it "requires permission confirmation and all pages before publication" do
    sign_in_as admin
    version = translation
    post publish_pool_translation_path(version), params: { permission_reference: "Test", permission_confirmed: "1" }
    expect(version.reload).not_to be_published
    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }
    post publish_pool_translation_path(version), params: { permission_reference: "Test" }
    expect(version.reload).not_to be_published
  end

  it "lets the creator add a new page to an ongoing published Pool without replacing published pages" do
    creator = create(:user)
    version = PoolTranslation.create!(pool: pool, creator: creator, language: "RU", translated_name: localized_title)
    version.pages.create!(post: source_post, image: image)
    version.update!(permission_reference: "Permission for this Pool", published_at: Time.current)
    next_post = CurrentUser.scoped(admin) { create(:post) }
    CurrentUser.scoped(admin) { pool.update!(post_ids: [source_post.id, next_post.id]) }

    sign_in_as creator
    get manage_pool_translation_path(version, post_id: next_post.id)
    expect(response.parsed_body.at_css("form.translation-upload-form:not([hidden]) #translation-upload-submit")).to be_present
    expect(response.parsed_body.at_css("form.translation-upload-form")["data-published"]).to eq("true")

    post add_page_pool_translation_path(version), params: { post_id: next_post.id, image: image }
    expect(response).to redirect_to(manage_pool_translation_path(version, post_id: next_post.id))
    expect(version.reload).to be_published
    expect(version.pages.pluck(:post_id)).to contain_exactly(source_post.id, next_post.id)

    get manage_pool_translation_path(version, post_id: source_post.id)
    expect(response.parsed_body.at_css("form.translation-upload-form[hidden]")).to be_present
    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }, headers: { "ACCEPT" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to include("Unpublish before replacing")
    expect(version.reload).to be_published
  end

  it "does not let a member upload to someone else's translation" do
    sign_in_as create(:user)
    version = translation
    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }
    expect(version.pages.count).to eq(0)
  end

  it "rejects a non-image upload" do
    sign_in_as admin
    version = translation
    text_file = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/staff_file.txt"), "text/plain")
    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: text_file }
    expect(response).to redirect_to(manage_pool_translation_path(version, post_id: source_post.id))
    expect(version.pages.count).to eq(0)
  end

  it "asks which Pool to use when a Post has two translations in the same language" do
    first = translation
    first.pages.create!(post: source_post, image: image)
    first.update!(permission_reference: "Test", published_at: Time.current)

    second_pool = CurrentUser.scoped(admin) { create(:pool, post_ids: [source_post.id]) }
    second = PoolTranslation.create!(pool: second_pool, creator: admin, language: "RU", translated_name: "Another translated title")
    second_page = second.pages.create!(post: source_post, image: image)
    second.update!(permission_reference: "Test", published_at: Time.current)

    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Choose a translation")
    expect(response.body).to include(translated_post_path(post_id: source_post.id, language: "RU", pool_id: first.pool_id))
    expect(response.body).to include(translated_post_path(post_id: source_post.id, language: "RU", pool_id: second.pool_id))
  ensure
    FileUtils.rm_f(second_page.image_path) if second_page
  end

  it "pairs the selected comic page with its original Post ID" do
    sign_in_as admin
    second_post = CurrentUser.scoped(admin) { create(:post) }
    CurrentUser.scoped(admin) { pool.update!(post_ids: [source_post.id, second_post.id]) }

    get manage_pool_translation_path(translation, post_id: second_post.id)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Page 2 of 2", "##{second_post.id} → ##{second_post.id}-RU")
    expect(response.body).to include("name=\"post_id\"", "value=\"#{second_post.id}\"")

    post add_page_pool_translation_path(translation), params: { post_id: source_post.id, image: image }
    get post_path(source_post, pool_id: pool.id)
    expect(response.body).to include("post-language-select")
    get post_path(second_post, pool_id: pool.id)
    expect(response.body).not_to include("post-language-select")
  end

  it "shows page thumbnails, ZIP review controls, and limits uploads to source pages" do
    sign_in_as admin
    second_post = CurrentUser.scoped(admin) { create(:post) }
    outside_post = CurrentUser.scoped(admin) { create(:post) }
    CurrentUser.scoped(admin) { pool.update!(post_ids: [source_post.id, second_post.id]) }
    version = translation

    get manage_pool_translation_path(version)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css(".translation-page-link").size).to eq(2)
    expect(response.parsed_body.css(".translation-card-images img").size).to eq(2)
    expect(response.parsed_body.at_css("#translation-original-link[target='_blank']")).to be_present
    expect(response.parsed_body.css("#translation-original-tags .translation-tag-page").size).to eq(2)
    expect(response.parsed_body.at_css("#translation-archive-input[accept*='.zip']")).to be_present
    expect(response.parsed_body.at_css("#translation-batch-input[multiple]")).to be_present
    expect(response.parsed_body.at_css("#translation-archive-save")).to be_present
    expect(response.parsed_body.at_css("#translation-next-page")).to be_present
    expect(response.body.index('class="translation-compare"')).to be < response.body.index('class="translation-page-list"')

    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }, headers: { "ACCEPT" => "application/json" }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body["image_url"]).to eq(pool_translation_page_image_path(version.pages.find_by!(post_id: source_post.id)))
    post add_page_pool_translation_path(version), params: { post_id: second_post.id, image: image }, headers: { "ACCEPT" => "application/json" }
    expect(response).to have_http_status(:ok)
    expect(version.pages.count).to eq(pool.post_ids.size)

    post add_page_pool_translation_path(version), params: { post_id: outside_post.id, image: image }, headers: { "ACCEPT" => "application/json" }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to include("cannot upload more translated pages")
    expect(version.pages.count).to eq(2)

    post add_page_pool_translation_path(version), params: { post_id: source_post.id, image: image }, headers: { "ACCEPT" => "application/json" }
    expect(response).to have_http_status(:ok)
    expect(version.pages.count).to eq(2)
  end
end
