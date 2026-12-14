-- فهارس الأداء: استعلامان في التطبيق بيعملوا مسح كامل وترتيب من غير فهرس.

-- 1) قائمة المتاجر في الرئيسية: active + ترتيب name
create index if not exists stores_active_name_idx
  on public.stores (name)
  where active;

-- 2) شاشة التاجر: طلبات متجر واحد، الأحدث الأول.
--
--    الفهرس على (store_id, created_at desc) مش (store_id, status, created_at desc)
--    وده مقصود: الاستعلام بيفلتر بـ status IN ('new','prep',...) وبيرتب بـ
--    created_at DESC مع LIMIT 50. لو status دخل وسط الفهرس، الترتيب بيتقطع
--    عند كل حالة، فالبوستجريس بيجمع كل الطلبات المطابقة ويرتبها.
--    بالشكل ده بيمشي على الفهرس من الأحدث للأقدم ويقف بعد أول ٥٠ صف.
--    مقاس على متجر عنده ١٠٠ ألف طلب: ٢٣-٢٥ مللي بالفهرس الثلاثي مقابل
--    ٠.٤-١.٢ مللي بالشكل ده.
create index if not exists orders_store_created_idx
  on public.orders (store_id, created_at desc);

-- ملاحظة مقصودة: مفيش فهرس على menu_items (created_at, id) هنا.
-- كان ليه معنى وقت ما التطبيق كان بينزّل كتالوج الأصناف كله ويرتبه بـ
-- created_at، والتحميل ده اتشال في نفس الفرق ده. منيو المتجر الواحد
-- بيتقرا بـ store_id وموجود ليه menu_items_store_id_idx أصلًا، فالفهرس
-- ده كان هيتصان على كل تعديل منيو من غير أي استعلام يستخدمه.
