"""Builds assets/food/foods.json for Plumb from:
  - Indian Nutrient Databank (INDB.xlsx): every recipe, per serving.
  - USDA FoodData Central SR Legacy (CC0): a curated list of basic foods, with
    real portion weights.
  - A few staples USDA lacks, with typical label values (marked as such).
  - USDA FNDDS (survey foods, CC0): everyday dishes and drinks as eaten, with
    portions, when a FNDDS folder is given.
  - More SR Legacy basics (fruit, vegetables, dairy, poultry, fish, legumes,
    nuts, grains, fats) with real portions.
Usage: python -I build_foods.py <INDB.xlsx> <sr_legacy_dir> <out.json> [fndds_dir]
"""
import csv, json, re, sys
sys.path.insert(0, __import__('os').path.dirname(__file__))
from xlsx import rows

indb_path, sr_dir, out_path = sys.argv[1:4]
fndds_dir = sys.argv[4] if len(sys.argv) > 4 else None

def clean(s):
    return re.sub(r'\s+', ' ', s.replace('\xa0', ' ')).strip()

def num(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None

foods = []

# Common foods rank first in search. Matched against names (case-insensitive, whole name).
COMMON_INDB = {
    'Chapati/Roti', 'Boiled rice (Uble chawal)', 'Washed moong dal (Dhuli moong ki dal)',
    'Plain parantha/paratha', 'Potato parantha/paratha (Aloo ka parantha/paratha)', 'Poha',
    'Idli', 'Plain dosa', 'Masala dosa', 'Kidney bean curry (Rajmah curry)', 'Paneer curry',
    'Pea paneer curry (Matar paneer)', 'Boiled egg (Ubla anda)', 'Plain omelette/omlet',
    'Hot tea (Garam Chai)', 'Instant coffee', 'Plain pulao', 'Mixed vegetable pulao',
    'Curd rice (Dahi bhaat/Dahi chawal/ Perugu annam/Daddojanam/Thayir saadam)',
    'Mutton biryani/biriyani', 'Vegetable biryani/biriyani', 'Poori', 'Semolina upma (Suji/Rava upma)',
    'Vegetable upma', 'Chicken curry', 'Butter chicken', 'Sambar', 'Kabuli channa curry',
    'Chickpeas curry (Safed channa curry)', 'Split bengal gram dal (Channa dal)',
    'Potato cauliflower (Aloo gobhi)', 'Cucumber raita (Kheere ka raita)',
    'Lemon rice (Pulihora, Elumichai sadam, Chitranna)', 'Egg sandwich (Ande ka sandwich)',
    'Chicken sandwich', 'Plain khitchdi (Plain khichri/khichdi)', 'Vegetable khichdi/khichri',
    'Vegetable poha', 'Gram flour and semolina chilla/cheela/savory pancake (Besan suji chilla/cheela)',
    'Moong dal stuffed cheela/chilla (Moong dal ka cheela/chilla)', 'Spinach paneer (Palak paneer)',
    'Fried Egg ', 'Scrambled egg (Ande ki bhurji)', 'Sweet Lassi (Meethi lassi)',
    'Mango milkshake (Aam milkshake)', 'Banana milkshake (Kele milkshake)', 'Egg curry (Anda curry)',
    'Fish curry (Machli curry)', 'Arhar with spinach (Arhar dal aur palak)',
}

PIECE_UNITS = {'poori', 'cheela', 'vada', 'pakora', 'cutlet', 'biscuit', 'cookie', 'ladoo', 'egg',
               'idli', 'dosa', 'chapati', 'parantha', 'slice', 'sandwich', 'triangle', 'piece',
               'pancake', 'burfi', 'tart', 'samosa', 'kachori', 'roll', 'tikki', 'kabab', 'bhatura',
               'uttapam', 'muffin', 'bun', 'large piece', 'small piece', 'bonda', 'gulab jamun',
               'appam', 'muthia', 'gunjia', 'kofta', 'toast', 'chop', 'fillet', 'burger'}
dropped = []

# --- 1. INDB recipes ---------------------------------------------------------
it = rows(indb_path)
h = next(it)
ix = {k: i for i, k in enumerate(h)}
indb_names = set()
for r in it:
    r = r + [''] * (len(h) - len(r))
    name = clean(r[ix['food_name']])
    kcal = num(r[ix['unit_serving_energy_kcal']])
    prot = num(r[ix['unit_serving_protein_g']])
    fat = num(r[ix['unit_serving_fat_g']])
    carb = num(r[ix['unit_serving_carb_g']])
    if not name or kcal is None or prot is None or kcal <= 0:
        continue
    unit = clean(r[ix['servings_unit']]) or 'serving'
    # Deep-fried dishes in INDB count all the frying oil as eaten, so their
    # calories come out several times too high (a poori at 900+ kcal). Those
    # are left out; typical values for the common ones are added below.
    if kcal > 900 or (unit in PIECE_UNITS and kcal > 450):
        dropped.append(name)
        continue
    indb_names.add(r[ix['food_name']].replace('\xa0', ' ').strip())
    foods.append({
        'i': 'in:' + r[ix['food_code']],
        'n': name,
        'u': unit,
        'k': round(kcal),
        'p': round(prot, 1),
        'f': round(fat or 0, 1),
        'cb': round(carb or 0, 1),
        'c': 1 if clean(r[ix['food_name']]) in {clean(x) for x in COMMON_INDB} else 0,
    })

# --- 2. USDA basics ------------------------------------------------------------
# (display name, exact USDA description, portion keyword or None for 100 g, common?)
USDA = [
    ('Egg, boiled', 'Egg, whole, cooked, hard-boiled', 'large', 1),
    ('Egg, raw', 'Egg, whole, raw, fresh', 'large', 1),
    ('Egg white', 'Egg, white, raw, fresh', 'large', 1),
    ('Egg, fried', 'Egg, whole, cooked, fried', 'large', 0),
    ('Egg, scrambled', 'Egg, whole, cooked, scrambled', 'large', 0),
    ('Chicken breast, cooked', 'Chicken, broilers or fryers, breast, meat only, cooked, roasted', None, 1),
    ('Chicken breast, raw', 'Chicken, broiler or fryers, breast, skinless, boneless, meat only, raw', None, 1),
    ('Chicken thigh, cooked', 'Chicken, broilers or fryers, thigh, meat only, cooked, roasted', None, 0),
    ('Tuna, canned in water', 'Fish, tuna, light, canned in water, without salt, drained solids', None, 0),
    ('Salmon, cooked', 'Fish, salmon, Atlantic, farmed, cooked, dry heat', None, 0),
    ('Tilapia, cooked', 'Fish, tilapia, cooked, dry heat', None, 0),
    ('Prawns/shrimp, cooked', 'Crustaceans, shrimp, cooked', None, 0),
    ('Mutton/lamb, cooked', 'Lamb, ground, cooked, broiled', None, 0),
    ('Milk, whole', 'Milk, whole, 3.25% milkfat, with added vitamin D', 'cup', 1),
    ('Milk, toned (2%)', 'Milk, reduced fat, fluid, 2% milkfat, with added vitamin A and vitamin D', 'cup', 1),
    ('Milk, skimmed', 'Milk, nonfat, fluid, with added vitamin A and vitamin D (fat free or skim)', 'cup', 0),
    ('Curd/yogurt, plain', 'Yogurt, plain, whole milk', 'cup', 1),
    ('Greek yogurt, plain', "Yogurt, Greek, plain, nonfat (Includes foods for USDA's Food Distribution Program)", 'container', 0),
    ('Cheese, mozzarella', 'Cheese, mozzarella, whole milk', None, 0),
    ('Cottage cheese', 'Cheese, cottage, lowfat, 2% milkfat', 'cup', 0),
    ('Butter', 'Butter, salted', 'tbsp', 0),
    ('Ghee', 'Butter oil, anhydrous', 'tbsp', 1),
    ('Oats, dry', 'Oats (Includes foods for USDA\'s Food Distribution Program)', 'cup', 1),
    ('Rice, white, cooked', 'Rice, white, long-grain, regular, enriched, cooked', 'cup', 0),
    ('Rice, brown, cooked', "Rice, brown, long-grain, cooked (Includes foods for USDA's Food Distribution Program)", 'cup', 0),
    ('Bread, whole-wheat', 'Bread, whole-wheat, commercially prepared', 'slice', 1),
    ('Bread, white', 'Bread, white, commercially prepared (includes soft bread crumbs)', 'slice', 1),
    ('Pasta, cooked', 'Pasta, cooked, enriched, without added salt', 'cup', 0),
    ('Quinoa, cooked', 'Quinoa, cooked', 'cup', 0),
    ('Corn flakes', 'Cereals ready-to-eat, RALSTON Corn Flakes', 'cup', 0),
    ('Chickpeas, boiled', 'Chickpeas (garbanzo beans, bengal gram), mature seeds, cooked, boiled, without salt', 'cup', 0),
    ('Lentils, boiled', 'Lentils, mature seeds, cooked, boiled, without salt', 'cup', 0),
    ('Kidney beans, boiled', 'Beans, kidney, all types, mature seeds, cooked, boiled, without salt', 'cup', 0),
    ('Tofu, firm', 'Tofu, raw, firm, prepared with calcium sulfate', None, 0),
    ('Peanuts, roasted', 'Peanuts, all types, dry-roasted, without salt', 'oz', 1),
    ('Peanut butter', 'Peanut butter, smooth style, without salt', 'tbsp', 1),
    ('Almonds', 'Nuts, almonds', 'oz', 1),
    ('Cashews', 'Nuts, cashew nuts, raw', 'oz', 0),
    ('Walnuts', 'Nuts, walnuts, english', 'oz', 0),
    ('Chia seeds', 'Seeds, chia seeds, dried', 'oz', 0),
    ('Flaxseed', 'Seeds, flaxseed', 'tbsp', 0),
    ('Banana', 'Bananas, raw', 'medium', 1),
    ('Apple', 'Apples, raw, with skin (Includes foods for USDA\'s Food Distribution Program)', 'medium', 1),
    ('Orange', 'Oranges, raw, all commercial varieties', 'medium', 0),
    ('Mango', 'Mangos, raw', 'fruit', 0),
    ('Grapes', 'Grapes, red or green (European type, such as Thompson seedless), raw', 'cup', 0),
    ('Papaya', 'Papayas, raw', 'cup', 0),
    ('Watermelon', 'Watermelon, raw', 'cup', 0),
    ('Guava', 'Guavas, common, raw', 'fruit', 0),
    ('Pomegranate', 'Pomegranates, raw', 'pomegranate', 0),
    ('Pineapple', 'Pineapple, raw, all varieties', 'cup', 0),
    ('Strawberries', 'Strawberries, raw', 'cup', 0),
    ('Dates', 'Dates, medjool', 'date', 0),
    ('Potato, boiled', 'Potatoes, boiled, cooked in skin, flesh, without salt', 'medium', 0),
    ('Sweet potato, baked', 'Sweet potato, cooked, baked in skin, flesh, without salt', 'medium', 0),
    ('Broccoli, boiled', 'Broccoli, cooked, boiled, drained, without salt', 'cup', 0),
    ('Spinach, raw', 'Spinach, raw', 'cup', 0),
    ('Cucumber', 'Cucumber, with peel, raw', 'cup', 0),
    ('Tomato', 'Tomatoes, red, ripe, raw, year round average', 'medium', 0),
    ('Carrot', 'Carrots, raw', 'medium', 0),
    ('Onion', 'Onions, raw', 'medium', 0),
    ('Olive oil', 'Oil, olive, salad or cooking', 'tablespoon', 0),
    ('Coconut oil', 'Oil, coconut', 'tablespoon', 0),
    ('Sugar', 'Sugars, granulated', 'tsp', 0),
    ('Honey', 'Honey', 'tbsp', 0),
    ('Dark chocolate (70-85%)', 'Chocolate, dark, 70-85% cacao solids', 'oz', 0),
    ('Black coffee', 'Beverages, coffee, brewed, prepared with tap water', 'cup', 0),
    ('Cola', 'Beverages, carbonated, cola, regular', None, 0),
    ('Orange juice', "Orange juice, raw (Includes foods for USDA's Food Distribution Program)", 'cup', 0),
]

foods_csv = {}
with open(f'{sr_dir}/food.csv', encoding='utf-8') as f:
    for r in csv.DictReader(f):
        foods_csv[r['description']] = r['fdc_id']
wanted = {foods_csv[d]: (name, d, por, c) for name, d, por, c in USDA if d in foods_csv}
missing = [d for _, d, _, _ in USDA if d not in foods_csv]

nut = {}  # fdc_id -> {1008: kcal, 1003: protein, 1004: fat, 1005: carbs} per 100 g
with open(f'{sr_dir}/food_nutrient.csv', encoding='utf-8') as f:
    for r in csv.DictReader(f):
        if r['fdc_id'] in wanted and r['nutrient_id'] in ('1008', '1003', '1004', '1005'):
            nut.setdefault(r['fdc_id'], {})[r['nutrient_id']] = float(r['amount'])

units = {}
with open(f'{sr_dir}/measure_unit.csv', encoding='utf-8') as f:
    for r in csv.DictReader(f):
        units[r['id']] = r['name']
portions = {}
with open(f'{sr_dir}/food_portion.csv', encoding='utf-8') as f:
    for r in csv.DictReader(f):
        if r['fdc_id'] in wanted:
            label = ' '.join(x for x in [r['amount'] if r['amount'] not in ('', '1', '1.0') else '',
                                         r['modifier'] or units.get(r['measure_unit_id'], '')] if x)
            portions.setdefault(r['fdc_id'], []).append((label.strip(), float(r['gram_weight'])))

for fid, (name, desc, por, common) in wanted.items():
    n = nut.get(fid, {})
    if '1008' not in n or '1003' not in n:
        missing.append(desc + ' (no kcal/protein)')
        continue
    k100, p100 = n['1008'], n['1003']
    unit, grams = '100 g', 100.0
    if por:
        cands = [p for p in portions.get(fid, []) if por in p[0].lower()]
        if cands:
            unit, grams = cands[0]
            unit = re.sub(r'\s+', ' ', unit)
    foods.append({
        'i': 'us:' + fid,
        'n': name,
        'u': unit,
        'g': round(grams, 1),
        'k': round(k100 * grams / 100),
        'p': round(p100 * grams / 100, 1),
        'f': round(n.get('1004', 0) * grams / 100, 1),
        'cb': round(n.get('1005', 0) * grams / 100, 1),
        'c': common,
    })

# --- 3. Staples USDA lacks: typical label values --------------------------------
# (name, unit, grams, kcal, protein, common, fat, carbs)
TYPICAL = [
    ('Whey protein', '1 scoop (30 g)', 30, 120, 24, 1, 1.5, 3),
    ('Soya chunks, dry', '100 g', 100, 345, 52, 1, 0.5, 33),
    ('Paneer', '100 g', 100, 265, 18.3, 1, 20.8, 1.2),
    ('Protein bar', '1 bar (60 g)', 60, 210, 20, 0, 7, 20),
    ('Sattu (roasted gram flour)', '100 g', 100, 406, 22, 0, 7, 65),
    ('Makhana (fox nuts)', '1 cup (30 g)', 30, 105, 3, 0, 0.1, 23),
    # Fried staples, replacing the INDB entries that count all the frying oil.
    ('Poori', '1 poori', 25, 100, 2, 1, 5, 12),
    ('Samosa, potato', '1 samosa', 70, 260, 4, 1, 15, 27),
    ('Pakora, mixed vegetable', '1 plate (6 pieces)', 100, 300, 7, 0, 18, 27),
    ('Medu vada', '1 vada', 50, 140, 4, 0, 7, 15),
    ('Bhatura', '1 bhatura', 80, 300, 6, 0, 14, 37),
    ('Aloo tikki', '1 tikki', 60, 150, 2.5, 0, 8, 18),
    ('Kachori', '1 kachori', 50, 190, 3.5, 0, 11, 19),
    ('Gulab jamun', '1 piece', 40, 150, 2, 0, 6, 22),
    ('Vegetable cutlet', '1 cutlet', 50, 110, 2, 0, 5, 14),
]
for name, unit, g, k, p, c, fat, carb in TYPICAL:
    foods.append({'i': 'ty:' + re.sub(r'[^a-z]+', '_', name.lower()).strip('_'),
                  'n': name, 'u': unit, 'g': g, 'k': k, 'p': p, 'f': fat, 'cb': carb,
                  'c': c, 't': 1})

# --- 4. More foods: wider SR Legacy basics and FNDDS dishes -----------------
def norm(name):
    return re.sub(r'[^a-z0-9]+', ' ', name.lower()).strip()

seen = {norm(f['n']) for f in foods}
seen_ids = {f['i'] for f in foods}

PREFERRED = ('piece', 'cup', 'slice', 'medium', 'small', 'large', 'serving', 'bowl', 'roti',
             'naan', 'idli', 'dosa', 'tbsp', 'tablespoon', 'oz', 'glass', 'bar', 'egg', 'fillet')

def best_portion(rows_for_food):
    """The most everyday usable portion: a real weight, an ordinary word
    ("1 cup", "1 piece") over odd ones ("individual school container")."""
    usable = [(l, g) for l, g in rows_for_food if g > 0 and 'not specified' not in l.lower()]
    if not usable:
        return None
    def rank(p):
        words = re.sub(r'^[\d/.\s]+', '', p[0].lower()).split()
        first = words[0] if words else ''
        if first.rstrip('s,') in PREFERRED:
            return 0
        return 1 if len(words) <= 2 and not any(w[:1].isupper() for w in p[0].split()[1:]) else 2
    return min(usable, key=rank)

def add(prefix, fid, name, portion, n100, common=0):
    key = norm(name)
    if not key or key in seen or prefix + fid in seen_ids:
        return False
    if '1008' not in n100 or '1003' not in n100:
        return False
    unit, grams = portion if portion else ('100 g', 100.0)
    if grams <= 0:
        return False
    k = n100['1008'] * grams / 100
    # Same rule as INDB: over 900 kcal per unit is a platter, not a portion.
    if round(k) < 1 or k > 900:
        return False
    seen.add(key)
    seen_ids.add(prefix + fid)
    foods.append({
        'i': prefix + fid, 'n': name, 'u': unit, 'g': round(grams, 1),
        'k': round(k), 'p': round(n100['1003'] * grams / 100, 1),
        'f': round(n100.get('1004', 0) * grams / 100, 1),
        'cb': round(n100.get('1005', 0) * grams / 100, 1), 'c': common,
    })
    return True

# FNDDS uses the older nutrient numbers: 208 kcal, 203 protein, 204 fat, 205 carbs.
NUTRIENT_IDS = {'1008': '1008', '1003': '1003', '1004': '1004', '1005': '1005',
                '208': '1008', '203': '1003', '204': '1004', '205': '1005'}

def load_nutrients(path, ids):
    out = {}
    with open(path, encoding='utf-8') as f:
        for r in csv.DictReader(f):
            nid = NUTRIENT_IDS.get(r['nutrient_id'])
            if nid and r['fdc_id'] in ids:
                out.setdefault(r['fdc_id'], {})[nid] = float(r['amount'])
    return out

# 4a. SR Legacy: plain ingredients from the groups people log most.
SR_GROUPS = {'1', '4', '5', '9', '11', '12', '15', '16', '20'}
SKIP = re.compile(r'babyfood|commodity|industrial|mechanically|imported|includes foods for usda|'
                  r'separable fat|by-products|raw, frozen|unprepared', re.I)
sr_pick = {}
with open(f'{sr_dir}/food.csv', encoding='utf-8') as f:
    for r in csv.DictReader(f):
        d = r['description']
        if r['food_category_id'] in SR_GROUPS and not SKIP.search(d) and d.count(',') <= 3:
            sr_pick[r['fdc_id']] = d
sr_nut = load_nutrients(f'{sr_dir}/food_nutrient.csv', set(sr_pick))
sr_por = {}
with open(f'{sr_dir}/food_portion.csv', encoding='utf-8') as f:
    for r in csv.DictReader(f):
        if r['fdc_id'] in sr_pick:
            label = ' '.join(x for x in [r['amount'] if r['amount'] not in ('', '1', '1.0') else '',
                                         r['modifier'] or units.get(r['measure_unit_id'], '')] if x)
            sr_por.setdefault(r['fdc_id'], []).append((re.sub(r'\s+', ' ', label).strip(),
                                                        float(r['gram_weight'] or 0)))
sr_added = 0
for fid, d in sr_pick.items():
    if add('us:', fid, d, best_portion(sr_por.get(fid, [])), sr_nut.get(fid, {})):
        sr_added += 1

# 4b. FNDDS: dishes and drinks as eaten. A few everyday ones rank as staples.
COMMON_FN = {'Dal', 'Bread, naan', 'Idli', 'Dosa, plain', 'Chicken curry', 'Biryani with chicken',
             'Samosa', 'Palak Paneer', 'Vegetable curry', 'Lentil curry', 'Fish curry',
             'Bread, chappatti or roti', 'Pizza, cheese, from frozen, thin crust',
             'Oatmeal, regular or quick, made with water, no added fat', 'Peanut butter'}
fn_added = 0
if fndds_dir:
    skip_cats = set()
    with open(f'{fndds_dir}/wweia_food_category.csv', encoding='utf-8') as f:
        for r in csv.DictReader(f):
            name = r['wweia_food_category_description'].lower()
            if any(w in name for w in ('baby', 'formula', 'human milk', 'water', 'not included')):
                skip_cats.add(r['wweia_food_category'])
    fn_pick = {}
    with open(f'{fndds_dir}/food.csv', encoding='utf-8') as f:
        for r in csv.DictReader(f):
            if r['food_category_id'] not in skip_cats and 'baby' not in r['description'].lower():
                fn_pick[r['fdc_id']] = r['description']
    fn_nut = load_nutrients(f'{fndds_dir}/food_nutrient.csv', set(fn_pick))
    fn_por = {}
    with open(f'{fndds_dir}/food_portion.csv', encoding='utf-8') as f:
        for r in csv.DictReader(f):
            if r['fdc_id'] in fn_pick:
                fn_por.setdefault(r['fdc_id'], []).append(
                    (re.sub(r'\s+', ' ', r['portion_description']).strip(), float(r['gram_weight'] or 0)))

    def tidy(d):
        # "Rice, brown, NS as to fat" -> "Rice, brown"; drop NFS and "NS as to" notes.
        d = re.sub(r',\s*(NFS|NS as to [^,]*|from [^,]*restaurant[^,]*)', '', d)
        return re.sub(r'\s+', ' ', d).strip(' ,')

    for fid, d in fn_pick.items():
        portion = best_portion(fn_por.get(fid, []))
        if portion:
            label, grams = portion
            # "1 cup" stays; "1 roti (6\" dia)" keeps its words.
            portion = (re.sub(r'^1\s+', '', label), grams)
        name = tidy(d)
        if add('fn:', fid, name, portion, fn_nut.get(fid, {}), 1 if name in COMMON_FN else 0):
            fn_added += 1
print('extra sr', sr_added, 'fndds', fn_added)

foods.sort(key=lambda f: (-f['c'], f['n'].lower()))
with open(out_path, 'w', encoding='utf-8') as f:
    json.dump({'version': 1,
               'sources': {
                   'in': 'Indian Nutrient Databank (INDB) 2024, values per serving',
                   'us': 'USDA FoodData Central, SR Legacy 2018 (CC0)',
                   'fn': 'USDA FoodData Central, FNDDS 2021-2023 survey foods (CC0)',
                   'ty': 'Typical label values; check your pack'},
               'foods': foods}, f, ensure_ascii=False, separators=(',', ':'))

print('foods', len(foods), 'common', sum(f['c'] for f in foods))
print('indb', sum(1 for f in foods if f['i'].startswith('in:')), 'usda', sum(1 for f in foods if f['i'].startswith('us:')))
print('MISSING USDA:', *missing, sep='\n  ')
print('dropped (fried, implausible):', len(dropped))
print('COMMON INDB not found:', sorted(n for n in COMMON_INDB if clean(n) not in {clean(x) for x in indb_names}))
