-- Demo clinicians so "Find care" and booking work on a fresh project.
-- Safe to re-run: matched by display_name.
INSERT INTO public.providers (display_name, specialty, bio, location, rating, years_experience, accepts_insurance, telemedicine_enabled, is_active)
SELECT v.display_name, v.specialty, v.bio, v.location, v.rating, v.years_experience, true, true, true
FROM (VALUES
  ('Dr. Amara Okafor', 'General Practice', 'Family physician focused on preventive care and same-day consultations.', 'Nairobi Central Clinic', 4.9, 12),
  ('Dr. Daniel Mwangi', 'Cardiology', 'Cardiologist treating hypertension, arrhythmia and post-operative follow-up.', 'Nairobi Heart Centre', 4.8, 15),
  ('Dr. Sofia Patel', 'Dermatology', 'Dermatologist for skin, hair and nail concerns, with telemedicine reviews.', 'Westlands Skin Clinic', 4.7, 9),
  ('Dr. James Carter', 'Mental Health', 'Licensed therapist for stress, anxiety, sleep and mood support.', 'Telehealth only', 4.9, 11)
) AS v(display_name, specialty, bio, location, rating, years_experience)
WHERE NOT EXISTS (SELECT 1 FROM public.providers p WHERE p.display_name = v.display_name);

-- Weekday availability (09:00–17:00) for every seeded provider that has none.
INSERT INTO public.provider_availability (provider_id, weekday, start_time, end_time)
SELECT p.id, d.weekday, TIME '09:00', TIME '17:00'
FROM public.providers p
CROSS JOIN (VALUES (1), (2), (3), (4), (5)) AS d(weekday)
WHERE p.display_name IN ('Dr. Amara Okafor', 'Dr. Daniel Mwangi', 'Dr. Sofia Patel', 'Dr. James Carter')
  AND NOT EXISTS (SELECT 1 FROM public.provider_availability a WHERE a.provider_id = p.id);
