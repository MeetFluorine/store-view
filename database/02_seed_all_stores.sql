-- ============================================================
-- Store View — seed all 53 Dedicated stores with circles
-- Run in Supabase Dashboard -> SQL Editor -> New query -> Run
-- Project: Store-view (wrqiauoxcoivplnfvhhx)
-- Safe to re-run (idempotent): existing stores are updated to
-- the name/circle below, missing stores are inserted.
-- Notes:
--  * IXR_DS_Ranchi circle changes JHR -> BHJ (per 22 Dec list).
--  * CBE_DS_Comibatore code spelling kept exactly as given;
--    display name is Coimbatore.
--  * PNY_DS_Ponducherry code kept as given; name Pondicherry.
--  * YJUD_DS_Yamunagar kept as given (not Yamunanagar).
--  * JDP_DS_MahaveerNagar display name stays Jodhpur.
-- Stores with no photos stay hidden in the public gallery for
-- that month; they show in Admin -> Manage Stores.
-- ============================================================

insert into public.stores (code, name, circle) values
  ('IXR_DS_Ranchi', 'Ranchi', 'BHJ'),
  ('IDR_DS_Tilaknagar', 'Tilaknagar', 'MPCG'),
  ('BPL_DS_Chunabhatti', 'Chunabhatti', 'MPCG'),
  ('BAP_DS_Bilaspur', 'Bilaspur', 'MPCG'),
  ('BIA_DS_Bhilai', 'Bhilai', 'MPCG'),
  ('HBD_DS_Narmadapuram', 'Narmadapuram', 'MPCG'),
  ('RTM_DS_Ratlam', 'Ratlam', 'MPCG'),
  ('MDS_DS_Mandsaur', 'Mandsaur', 'MPCG'),
  ('GWL_DS_Gwalior', 'Gwalior', 'MPCG'),
  ('SCL_DS_Silchar', 'Silchar', 'NESA'),
  ('BTE_DS_Bharatpur', 'Bharatpur', 'RAJ'),
  ('UDR_DS_KhedaCircle', 'Kheda Circle', 'RAJ'),
  ('PTRD_DS_Bhiwadi', 'Bhiwadi', 'RAJ'),
  ('Jai_DS_ShastriNagar', 'Shastri Nagar', 'RAJ'),
  ('Jai_DS_KarniVihar', 'Karni Vihar', 'RAJ'),
  ('JDP_DS_MahaveerNagar', 'Jodhpur', 'RAJ'),
  ('KOT_DS_Kota', 'Kota', 'RAJ'),
  ('Jai_DS_Muralipura', 'Muralipura', 'RAJ'),
  ('ANG_DS_Savedi', 'Savedi', 'ROM'),
  ('NGP_DS_Wardhman', 'Wardhman', 'ROM'),
  ('KOP_DS_MangalwarPeth', 'Mangalwar Peth', 'ROM'),
  ('HTK_DS_Sangli', 'Sangli', 'ROM'),
  ('AK_DS_Akola', 'Akola', 'ROM'),
  ('KKDE_DS_Kurukshetra', 'Kurukshetra', 'UN-HAR'),
  ('YJUD_DS_Yamunagar', 'Yamunagar', 'UN-HAR'),
  ('PWL_DS_Palwal', 'Palwal', 'UN-HAR'),
  ('HAR_DS_Panchkula', 'Panchkula', 'UN-PUN'),
  ('CBE_DS_Comibatore', 'Coimbatore', 'TN'),
  ('MDU_DS_Sellur', 'Sellur', 'TN'),
  ('CHN_DS_Avadi', 'Avadi', 'TN'),
  ('CHN_DS_Velacherry', 'Velacherry', 'TN'),
  ('CHN_DS_Vadapalani', 'Vadapalani', 'TN'),
  ('CBE_DS_Podanur', 'Podanur', 'TN'),
  ('CBE_DS_Kalapatti', 'Kalapatti', 'TN'),
  ('ED_DS_Erode', 'Erode', 'TN'),
  ('CHN_DC_Thiruvottriyur', 'Thiruvottriyur', 'TN'),
  ('PNY_DS_Ponducherry', 'Pondicherry', 'TN'),
  ('CHN_DS_Padur', 'Padur', 'TN'),
  ('VLR_DC_Vellore', 'Vellore', 'TN'),
  ('CDD_Cuddalore_TH', 'Cuddalore', 'TN'),
  ('COK_DS_Cochin', 'Cochin', 'KER'),
  ('COK_DS_Thottekattukara', 'Thottekattukara', 'KER'),
  ('JHS_DS_Jhansi', 'Jhansi', 'UPE'),
  ('BLR_DS_JPNagar', 'JP Nagar', 'KK'),
  ('BLR_DS_Sarjapur', 'Sarjapur', 'KK'),
  ('SME_DS_Shivamogga', 'Shivamogga', 'KK'),
  ('BLR_DS_Kengeri', 'Kengeri', 'KK'),
  ('BLR_DS_Yelahanka', 'Yelahanka', 'KK'),
  ('CTC_DS_Cuttack', 'Cuttack', 'ORS'),
  ('CCU_DS_Belgharia', 'Belgharia', 'WB'),
  ('HYD_DS_Chengicherla', 'Chengicherla', 'APTG'),
  ('MBNR_DS_Mahbubnagar', 'Mahbubnagar', 'APTG'),
  ('BZA_DS_Vijayawada', 'Vijayawada', 'APTG')
on conflict (code) do update
  set name = excluded.name, circle = excluded.circle;

-- Verify: expect 53 rows from this list (plus any extra stores
-- added manually in Admin that are not in the list).
select circle, code, name from public.stores order by circle, name;
select count(*) as total_stores from public.stores;
