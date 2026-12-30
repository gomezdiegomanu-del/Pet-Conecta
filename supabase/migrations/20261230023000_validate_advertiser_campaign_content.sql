alter table public.advertising_requests
  add constraint advertising_requests_ad_title_length
    check (ad_title is null or char_length(ad_title) between 3 and 80) not valid,
  add constraint advertising_requests_ad_description_length
    check (ad_description is null or char_length(ad_description) <= 300) not valid,
  add constraint advertising_requests_website_url_https
    check (website_url is null or website_url like 'https://%') not valid,
  add constraint advertising_requests_whatsapp_length
    check (whatsapp is null or char_length(whatsapp) <= 40) not valid;
