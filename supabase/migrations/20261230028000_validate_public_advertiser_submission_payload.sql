alter policy "public can submit advertising requests"
on public.advertising_requests
with check (
  status = 'pending_review'
  and (
    (package_type = 'local' and amount_ars = 49000)
    or (package_type = 'regional' and amount_ars = 99000)
    or (package_type = 'national' and amount_ars = 199000)
  )
  and ad_title is not null
  and char_length(ad_title) between 3 and 80
  and ad_description is not null
  and char_length(ad_description) <= 300
  and flyer_path ~ '^advertiser-requests/[0-9a-fA-F-]{36}[.](jpg|jpeg|png|webp)$'
  and jsonb_typeof(promo_files) = 'array'
  and jsonb_array_length(promo_files) between 1 and 8
  and (website_url is null or website_url like 'https://%')
  and (whatsapp is null or char_length(whatsapp) <= 40)
);
