import '../models/menu_item.dart';

/// منيو المتاجر — نفس البيانات اللي في جدول `menu_items` على Supabase
/// (مشروع uxgwwgxozrrivaoyrsuq). كل صنف فيه الاسم والسعر والوصف والتصنيف،
/// وكل صنف مربوط بالمتجر عن طريق store_id.
///
/// الأسعار بالجنيه المصري زي ما هي في الداتابيز بالظبط، مفيش أي سعر متألّف.
/// المنيو محفوظ هنا كبيانات ثابتة لأن التطبيق لسه شغال على بيانات أوفلاين.
/// TODO: اقرأ المنيو من Supabase هنا بدل kStoreMenus
/// (from('menu_items').select().eq('store_id', storeId) مع فلتر available)

/// معرّف المتجر في التطبيق → store_id بتاعه في جدول stores على Supabase
const Map<String, String> kStoreSupabaseIds = {
  '1': 'koshary',
  '2': 'burger',
  '3': 'pizza',
  '4': 'coffee',
  '5': 'sweet',
  '6': 'grill',
  '7': 'market',
  '8': 'chicken',
  '9': 'juice',
};

/// المنيو مقسوم بالمفتاح store_id زي ما هو في الداتابيز
const Map<String, List<MenuItem>> kStoreMenus = {
  // كشري التحرير
  'koshary': <MenuItem>[
    // الأطباق
    MenuItem(
      name: 'طبق كشري كبير',
      description: 'نفس الطبق بحجم أكبر يكفي شخصين',
      price: 60,
      category: 'الأطباق',
    ),
    MenuItem(
      name: 'كشري باللحمة',
      description: 'كشري كبير مع قطع لحم مشوية',
      price: 95,
      category: 'الأطباق',
    ),
    MenuItem(
      name: 'طاجن مسقعة',
      description: 'باذنجان وفلفل بالصلصة في الطاجن',
      price: 40,
      category: 'الأطباق',
    ),
    MenuItem(
      name: 'طبق كشري وسط',
      description: 'عدس وأرز ومكرونة بالصلصة والبصل المحمر',
      price: 45,
      category: 'الأطباق',
    ),
    // مع الطلب
    MenuItem(
      name: 'سلطة خضراء',
      description: 'طماطم وخيار وجرجير بالليمون',
      price: 15,
      category: 'مع الطلب',
    ),
    MenuItem(
      name: 'أرز بلبن',
      description: 'حلو بلدي بارد بالقشطة',
      price: 25,
      category: 'مع الطلب',
    ),
  ],
  // برجر هاوس
  'burger': <MenuItem>[
    // البرجر
    MenuItem(
      name: 'تشيز برجر دبل',
      description: 'قطعتين لحم مع جبنة شيدر وصوص خاص',
      price: 85,
      category: 'البرجر',
    ),
    MenuItem(
      name: 'برجر فراخ كريسبي',
      description: 'صدور فراخ مقرمشة مع مايونيز',
      price: 70,
      category: 'البرجر',
    ),
    MenuItem(
      name: 'برجر لحم سنجل',
      description: 'قطعة لحم مع خس وطماطم',
      price: 60,
      category: 'البرجر',
    ),
    // مع الطلب
    MenuItem(
      name: 'بطاطس مقلية',
      description: 'بطاطس مقرمشة بالملح',
      price: 30,
      category: 'مع الطلب',
    ),
    MenuItem(
      name: 'بطاطس بالجبنة',
      description: 'بطاطس مع صوص الجبنة الشيدر',
      price: 40,
      category: 'مع الطلب',
    ),
    MenuItem(
      name: 'بيبسي ٣٣٠ مل',
      description: 'مشروب غازي بارد',
      price: 15,
      category: 'مع الطلب',
    ),
  ],
  // بيتزا روميو
  'pizza': <MenuItem>[
    // البيتزا
    MenuItem(
      name: 'بيتزا مارغريتا',
      description: 'صلصة طماطم وموتزاريلا وريحان',
      price: 95,
      category: 'البيتزا',
    ),
    MenuItem(
      name: 'بيتزا سجق وفلفل',
      description: 'سجق حار مع فلفل ألوان',
      price: 120,
      category: 'البيتزا',
    ),
    MenuItem(
      name: 'بيتزا فراخ باربكيو',
      description: 'فراخ وصوص باربكيو وجبنة',
      price: 130,
      category: 'البيتزا',
    ),
    // إضافات
    MenuItem(
      name: 'عيش بالثوم',
      description: 'عيش محمص بالزبد والثوم',
      price: 25,
      category: 'إضافات',
    ),
    MenuItem(
      name: 'كوكاكولا ٥٠٠ مل',
      description: 'مشروب غازي',
      price: 20,
      category: 'إضافات',
    ),
  ],
  // قهوة النيل
  'coffee': <MenuItem>[
    // القهوة
    MenuItem(
      name: 'كابتشينو',
      description: 'إسبريسو مع رغوة حليب كثيفة',
      price: 40,
      category: 'القهوة',
    ),
    MenuItem(
      name: 'لاتيه',
      description: 'إسبريسو مع حليب سائل',
      price: 38,
      category: 'القهوة',
    ),
    MenuItem(
      name: 'أمريكانو',
      description: 'إسبريسو مع ماء ساخن',
      price: 30,
      category: 'القهوة',
    ),
    MenuItem(
      name: 'تركي سادة',
      description: 'قهوة تركي على الطريقة المصرية',
      price: 25,
      category: 'القهوة',
    ),
    // حلو مع القهوة
    MenuItem(
      name: 'كرواسون بالشوكولاتة',
      description: 'كرواسون طازج محشي شوكولاتة',
      price: 35,
      category: 'حلو مع القهوة',
    ),
    MenuItem(
      name: 'تشيز كيك',
      description: 'قطعة تشيز كيك بصوص التوت',
      price: 55,
      category: 'حلو مع القهوة',
    ),
  ],
  // حلويات العبد
  'sweet': <MenuItem>[
    // الحلويات
    MenuItem(
      name: 'بسبوسة باللبن',
      description: 'صينية صغيرة بسبوسة طرية',
      price: 60,
      category: 'الحلويات',
    ),
    MenuItem(
      name: 'كنافة بالكريمة',
      description: 'كنافة طازجة بالكريمة والقشطة',
      price: 75,
      category: 'الحلويات',
    ),
    MenuItem(
      name: 'بختة بالمكسرات',
      description: 'حلوى بالمكسرات وجوز الهند',
      price: 65,
      category: 'الحلويات',
    ),
    MenuItem(
      name: 'أم علي',
      description: 'طبق أم علي بالمكسرات',
      price: 70,
      category: 'الحلويات',
    ),
    // علب
    MenuItem(
      name: 'علبة مشكل ٥٠٠ جم',
      description: 'تشكيلة حلويات شرقية بالميزان',
      price: 180,
      category: 'علب',
    ),
  ],
  // مشويات الشرق
  'grill': <MenuItem>[
    // المشويات
    MenuItem(
      name: 'كباب وكفتة',
      description: 'طبق مشكل مع أرز وسلطة',
      price: 220,
      category: 'المشويات',
    ),
    MenuItem(
      name: 'فراخ مشوية نصف',
      description: 'فرخة مشوية على الفحم',
      price: 180,
      category: 'المشويات',
    ),
    MenuItem(
      name: 'ريش ضاني',
      description: 'ريش مشوية مع خبز بلدي',
      price: 260,
      category: 'المشويات',
    ),
    // مع الطلب
    MenuItem(
      name: 'أرز بالشعرية',
      description: 'طبق أرز مع شعرية محمرة',
      price: 35,
      category: 'مع الطلب',
    ),
    MenuItem(
      name: 'طحينة وسلطة',
      description: 'طحينة وسلطة خضراء',
      price: 25,
      category: 'مع الطلب',
    ),
  ],
  // سوبر ماركت المدينة
  'market': <MenuItem>[
    // أساسيات
    MenuItem(
      name: 'عيش بلدي (٥ أرغفة)',
      description: 'عيش بلدي طازج',
      price: 10,
      category: 'أساسيات',
    ),
    MenuItem(
      name: 'لبن ١ لتر',
      description: 'لبن كامل الدسم',
      price: 38,
      category: 'أساسيات',
    ),
    MenuItem(
      name: 'بيض (١٥ بيضة)',
      description: 'بيض أبيض طازج',
      price: 95,
      category: 'أساسيات',
    ),
    MenuItem(
      name: 'زيت عباد الشمس ١ لتر',
      description: 'زيت للطهي',
      price: 85,
      category: 'أساسيات',
    ),
    // بقالة
    MenuItem(
      name: 'أرز ١ كجم',
      description: 'أرز مصري',
      price: 45,
      category: 'بقالة',
    ),
    MenuItem(
      name: 'سكر ١ كجم',
      description: 'سكر أبيض',
      price: 40,
      category: 'بقالة',
    ),
    MenuItem(
      name: 'شاي ٢٥٠ جم',
      description: 'شاي ناعم',
      price: 55,
      category: 'بقالة',
    ),
  ],
  // دجاج كريسبي
  'chicken': <MenuItem>[
    // وجبات
    MenuItem(
      name: 'وجبة ٣ قطع',
      description: '٣ قطع دجاج مقرمش مع بطاطس وخبز',
      price: 140,
      category: 'وجبات',
    ),
    MenuItem(
      name: 'وجبة ٥ قطع',
      description: '٥ قطع دجاج مقرمش مع بطاطس',
      price: 190,
      category: 'وجبات',
    ),
    MenuItem(
      name: 'ساندوتش زنجر',
      description: 'ساندوتش دجاج حار مع مايونيز',
      price: 65,
      category: 'وجبات',
    ),
    // إضافات
    MenuItem(
      name: 'بطاطس كبيرة',
      description: 'بطاطس مقرمشة',
      price: 35,
      category: 'إضافات',
    ),
    MenuItem(
      name: 'كول سلو',
      description: 'سلطة كرنب بالمايونيز',
      price: 20,
      category: 'إضافات',
    ),
  ],
  // عصائر فريش
  'juice': <MenuItem>[
    // عصائر
    MenuItem(
      name: 'عصير برتقال',
      description: 'برتقال طازج معصور',
      price: 35,
      category: 'عصائر',
    ),
    MenuItem(
      name: 'عصير مانجو',
      description: 'مانجو طازج باللبن',
      price: 45,
      category: 'عصائر',
    ),
    MenuItem(
      name: 'ليمون بالنعناع',
      description: 'ليمون طازج مع نعناع',
      price: 30,
      category: 'عصائر',
    ),
    // ساندوتشات
    MenuItem(
      name: 'ساندوتش جبنة',
      description: 'جبنة بيضاء مع خيار وطماطم',
      price: 25,
      category: 'ساندوتشات',
    ),
    MenuItem(
      name: 'ساندوتش تونة',
      description: 'تونة مع مايونيز وخس',
      price: 40,
      category: 'ساندوتشات',
    ),
  ],
};

/// بترجع منيو المتجر. دلوقتي بترجع البيانات الثابتة اللي فوق،
/// وبعدين هتتنقل لقراءة من Supabase بنفس الشكل.
Future<List<MenuItem>> loadMenuItems(String storeId) async {
  // TODO: اقرأ من Supabase هنا بدل kStoreMenus
  final supabaseId = kStoreSupabaseIds[storeId] ?? storeId;
  return kStoreMenus[supabaseId] ?? const <MenuItem>[];
}
