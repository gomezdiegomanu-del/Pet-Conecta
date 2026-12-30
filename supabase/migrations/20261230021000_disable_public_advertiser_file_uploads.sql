-- Stop accepting advertiser submissions in the public campaign bucket.
-- New pending files must use the private advertiser-submissions bucket.
drop policy if exists "public can upload advertising flyers" on storage.objects;
