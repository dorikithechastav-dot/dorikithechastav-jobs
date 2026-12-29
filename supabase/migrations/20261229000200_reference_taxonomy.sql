insert into public.categories (slug, label, sort_order) values
  ('government', 'Government', 10),
  ('private', 'Private', 20),
  ('cooperative', 'Cooperative', 30),
  ('international', 'International', 40),
  ('research-science', 'Research & Science', 50),
  ('ai-technology', 'AI & Technology', 60),
  ('healthcare', 'Healthcare', 70),
  ('education', 'Education', 80),
  ('ngos-nonprofits', 'NGOs & Nonprofits', 90),
  ('skilled-unskilled', 'Skilled & Unskilled', 100),
  ('all-jobs', 'All Jobs', 110)
on conflict (slug) do update
set label = excluded.label,
    sort_order = excluded.sort_order;

insert into public.qualification_frameworks (
  framework_code, name, jurisdiction_code, reference_only
) values (
  'generic-learning-levels',
  'Generic qualification labels (not an equivalency framework)',
  '001',
  true
)
on conflict (framework_code) do update
set name = excluded.name,
    jurisdiction_code = excluded.jurisdiction_code,
    reference_only = true;

insert into public.qualification_levels (framework_id, level_code, label, display_order)
select framework.id, levels.level_code, levels.label, levels.display_order
from public.qualification_frameworks framework
cross join (
  values
    ('nursery', 'Nursery', 10),
    ('lkg', 'LKG', 20),
    ('ukg', 'UKG', 30),
    ('class-1', 'Class 1', 40),
    ('class-2', 'Class 2', 50),
    ('class-3', 'Class 3', 60),
    ('class-4', 'Class 4', 70),
    ('class-5', 'Class 5', 80),
    ('class-6', 'Class 6', 90),
    ('class-7', 'Class 7', 100),
    ('class-8', 'Class 8', 110),
    ('class-9', 'Class 9', 120),
    ('class-10', 'Class 10', 130),
    ('class-11', 'Class 11', 140),
    ('class-12', 'Class 12', 150),
    ('iti', 'ITI', 160),
    ('diploma', 'Diploma', 170),
    ('bachelors', 'Bachelor''s', 180),
    ('masters', 'Master''s', 190),
    ('phd', 'PhD', 200),
    ('professional', 'Professional qualification', 210)
) as levels(level_code, label, display_order)
where framework.framework_code = 'generic-learning-levels'
on conflict (framework_id, level_code) do update
set label = excluded.label,
    display_order = excluded.display_order;

