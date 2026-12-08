# Food data sources

`foods.json` is built by `tool/food/build_foods.py` from:

1. **Indian Nutrient Databank (INDB), 2024.** Vijayakumar A, et al. "Indian Nutrient
   Databank (INDB): A Comprehensive Open-Access Resource." *Current Developments in
   Nutrition*, 2024. Data: <https://github.com/lindsayjaacks/Indian-Nutrient-Databank-INDB->
   (file `INDB.xlsx`). Values used: energy (kcal) and protein (g) **per serving**.
   - The repository carries no licence file. It is described as open access; ask the
     authors before distributing the app publicly.
   - Per-100 g values are not used: recipe weights include cooking water, so they read low.
   - 144 deep-fried dishes are left out: their recipes count all the frying oil as eaten,
     giving calories several times too high. Typical values for common fried items are
     added instead (see 3).
   - 82 recipes without per-serving values are left out.

2. **USDA FoodData Central, SR Legacy (April 2018).** U.S. Department of Agriculture,
   Agricultural Research Service. <https://fdc.nal.usda.gov/>. Public domain (CC0 1.0).
   A curated list of basic foods, with USDA portion weights.

3. **Typical label values** for a few staples neither source covers well (whey protein,
   paneer, soya chunks, poori, samosa and similar). Marked in the app as typical; check
   the pack for exact numbers.
