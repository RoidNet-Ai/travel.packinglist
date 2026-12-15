enum Bag { day, caseBag, shared }

enum Trip { city, beach, winter, syria, turkey, umrah, camping, work }

enum Condition { rain, heat, laundry }

typedef Label = (String, String);
String local(Label label, bool ar) => ar ? label.$2 : label.$1;

const tripLabels = {
  Trip.city: ('Short city break', 'رحلة قصيرة إلى مدينة'),
  Trip.beach: ('Beach', 'رحلة إلى الشاطئ'),
  Trip.winter: ('Winter trip', 'رحلة شتوية'),
  Trip.syria: ('Family visit in Syria', 'زيارة الأهل في سوريا'),
  Trip.turkey: ('Family visit in Turkey', 'زيارة الأهل في تركيا'),
  Trip.umrah: ('Umrah', 'العمرة'),
  Trip.camping: ('Camping', 'تخييم'),
  Trip.work: ('Work trip', 'رحلة عمل'),
};

typedef Entry = (Bag, String, String);
const base = <Entry>[
  (Bag.day, 'Phone and cable', 'الهاتف وكابل الشحن'),
  (Bag.day, 'Power bank, charged', 'بطارية متنقلة مشحونة'),
  (Bag.day, 'Earplugs and eye mask', 'سدادات أذن وقناع عين'),
  (Bag.caseBag, 'One spare outfit in the day bag', 'طقم احتياطي في حقيبة اليد'),
  (Bag.day, 'Glasses or contact lens case', 'النظارة أو علبة العدسات'),
  (Bag.day, 'Personal medication, if needed', 'الأدوية الشخصية عند الحاجة'),
  (Bag.day, 'ID or passport for this trip', 'الهوية أو جواز السفر بحسب الرحلة'),
  (Bag.caseBag, 'Underwear and socks', 'ملابس داخلية وجوارب'),
  (Bag.caseBag, 'Day clothes', 'ملابس للنهار'),
  (Bag.caseBag, 'Sleepwear', 'ملابس النوم'),
  (Bag.caseBag, 'Toothbrush and toiletries', 'فرشاة الأسنان وأدوات النظافة'),
  (Bag.day, 'Wallet and bank cards', 'المحفظة والبطاقات البنكية'),
  (Bag.day, 'House keys, left somewhere safe', 'مفاتيح البيت في مكان آمن'),
  (Bag.caseBag, 'Laundry bag for worn clothes', 'كيس للملابس المستعملة'),
  (Bag.caseBag, 'Comfortable shoes you already wear', 'حذاء مريح مجرّب'),
  (Bag.day, 'Tissues and hand sanitiser', 'مناديل ومعقم يدين'),
];
const children = <Entry>[
  (Bag.day, 'Spare outfit in a small bag', 'طقم احتياطي في كيس صغير'),
  (Bag.day, 'Familiar snack and water bottle', 'وجبة خفيفة مألوفة وقارورة ماء'),
  (Bag.caseBag, 'Favorite bedtime item', 'غرض النوم المفضّل'),
  (
    Bag.caseBag,
    'Any diapers and wipes you use',
    'الحفاضات والمناديل التي تستخدمونها',
  ),
  (Bag.day, 'A toy or book for the journey', 'لعبة أو كتاب للطريق'),
  (
    Bag.day,
    'Child headphones, if you use them',
    'سماعات طفل إن كنتم تستخدمونها',
  ),
  (Bag.caseBag, 'Spare shoes for the child', 'حذاء احتياطي للطفل'),
];
const common = <Entry>[
  (Bag.shared, 'Wall charger and spare cable', 'شاحن حائط وكابل احتياطي'),
  (Bag.shared, 'Bag for dirty laundry', 'كيس للملابس المتسخة'),
  (Bag.shared, 'Small first-aid kit', 'علبة إسعافات أولية صغيرة'),
  (Bag.shared, 'Snacks for the journey', 'وجبات خفيفة للطريق'),
  (Bag.shared, 'Reusable shopping bag', 'حقيبة تسوق قابلة لإعادة الاستخدام'),
  (Bag.shared, 'Tape and spare zip bags', 'لاصق وأكياس بسحّاب احتياطية'),
  (Bag.shared, 'Small sewing kit', 'عدة خياطة صغيرة'),
  (
    Bag.shared,
    'Booking details saved offline',
    'تفاصيل الحجز محفوظة بلا إنترنت',
  ),
];
const templates = <Trip, List<Entry>>{
  Trip.city: [
    (Bag.caseBag, 'Broken-in walking shoes', 'حذاء مشي مجرّب ومريح'),
    (
      Bag.caseBag,
      'Light layer for indoor spaces',
      'طبقة خفيفة للأماكن المغلقة',
    ),
    (Bag.day, 'Foldable tote for the day', 'حقيبة قماش قابلة للطي للنهار'),
    (Bag.caseBag, 'One smarter outfit for the evening', 'طقم أنيق للمساء'),
    (
      Bag.shared,
      'Accommodation address written down',
      'عنوان مكان الإقامة مكتوب',
    ),
    (
      Bag.day,
      'Transit card or travel app ready',
      'بطاقة مواصلات أو تطبيق سفر جاهز',
    ),
    (Bag.shared, 'Umbrella that fits the day bag', 'مظلة تناسب حقيبة اليد'),
    (Bag.caseBag, 'Layers for air conditioning', 'طبقات لأماكن التكييف'),
  ],
  Trip.beach: [
    (Bag.caseBag, 'Swimwear and dry change', 'ملابس سباحة وطقم جاف'),
    (Bag.caseBag, 'Sandals and beach towel', 'صندل ومنشفة شاطئ'),
    (Bag.day, 'Hat and sunglasses', 'قبعة ونظارة شمسية'),
    (Bag.shared, 'Sunscreen and wet bag', 'واقٍ من الشمس وكيس للأغراض المبتلة'),
    (Bag.shared, 'Waterproof pouch for keys', 'كيس مقاوم للماء للمفاتيح'),
    (Bag.day, 'Lip balm with sun protection', 'مرطب شفاه بواقٍ من الشمس'),
    (Bag.shared, 'Beach bag that shakes out sand', 'حقيبة شاطئ تُنفض من الرمل'),
    (Bag.caseBag, 'Second swim set to rotate', 'طقم سباحة ثانٍ للتبديل'),
    (Bag.shared, 'Aloe or after-sun lotion', 'لوشن بعد الشمس'),
  ],
  Trip.winter: [
    (Bag.day, 'Gloves, warm hat and neck warmer', 'قفازات وقبعة دافئة ووشاح'),
    (Bag.caseBag, 'Thermal base layers', 'ملابس داخلية حرارية'),
    (Bag.caseBag, 'Insulating layer and winter coat', 'طبقة عازلة ومعطف شتوي'),
    (
      Bag.caseBag,
      'Warm socks and dry spare pair',
      'جوارب دافئة وزوج جاف احتياطي',
    ),
    (Bag.caseBag, 'Water-resistant shoes', 'حذاء مقاوم للماء'),
    (
      Bag.shared,
      'Bag for damp gloves and hats',
      'كيس للقفازات والقبعات الرطبة',
    ),
    (Bag.day, 'Hand warmers', 'مدفئات يدين'),
    (Bag.caseBag, 'Thick sleep socks', 'جوارب نوم سميكة'),
    (Bag.shared, 'Lip balm and hand cream', 'مرطب شفاه وكريم يدين'),
  ],
  Trip.syria: [
    (Bag.day, 'Host phone number saved offline', 'رقم المضيف محفوظ بلا إنترنت'),
    (Bag.caseBag, 'One outfit for family gatherings', 'طقم للزيارات العائلية'),
    (Bag.caseBag, 'Indoor slippers', 'شبشب للبيت'),
    (
      Bag.shared,
      'Family gifts labelled by household',
      'هدايا الأهل مع اسم كل عائلة',
    ),
    (
      Bag.shared,
      'Offline copies of documents you chose to bring',
      'نسخ محفوظة من المستندات التي اخترت أخذها',
    ),
    (
      Bag.shared,
      'Leave room for things family sends back',
      'اترك مساحة للأغراض التي قد يرسلها الأهل معك',
    ),
    (
      Bag.day,
      'Cash in small notes, if you carry it',
      'نقود بفئات صغيرة إن كنتم تحملونها',
    ),
    (Bag.shared, 'Charger for a second phone', 'شاحن لهاتف ثانٍ'),
    (Bag.caseBag, 'Modest outfit for visits', 'طقم محتشم للزيارات'),
  ],
  Trip.turkey: [
    (
      Bag.day,
      'Host address and phone saved offline',
      'عنوان المضيف ورقمه محفوظان بلا إنترنت',
    ),
    (Bag.caseBag, 'Clothes for family visits', 'ملابس للزيارات العائلية'),
    (
      Bag.caseBag,
      'House slippers and sleepwear pouch',
      'شبشب البيت وكيس لملابس النوم',
    ),
    (
      Bag.shared,
      'Gifts for hosts, packed separately',
      'هدايا للمضيفين مغلفة على حدة',
    ),
    (
      Bag.shared,
      'Empty tote for things coming home',
      'حقيبة قماش فارغة لأغراض العودة',
    ),
    (Bag.day, 'Transit card for the city', 'بطاقة مواصلات للمدينة'),
    (Bag.shared, 'Small gifts in hand luggage', 'هدايا صغيرة في حقيبة اليد'),
    (Bag.caseBag, 'Light jacket for evenings', 'سترة خفيفة للأمسيات'),
  ],
  Trip.camping: [
    (Bag.caseBag, 'Sleeping bag and mat', 'كيس نوم وفرشة'),
    (Bag.caseBag, 'Warm layer for the night', 'طبقة دافئة لليل'),
    (Bag.day, 'Head torch and spare batteries', 'كشاف رأس وبطاريات احتياطية'),
    (Bag.day, 'Insect repellent', 'طارد حشرات'),
    (
      Bag.shared,
      'Tent pegs, mallet and repair tape',
      'أوتاد خيمة ومطرقة ولاصق تصليح',
    ),
    (
      Bag.shared,
      'Water container and a way to boil water',
      'عبوة ماء ووسيلة لغلي الماء',
    ),
    (Bag.shared, 'Rubbish bags, packed out again', 'أكياس نفايات تُعاد معك'),
    (
      Bag.shared,
      'Matches or lighter in a dry bag',
      'أعواد ثقاب أو ولاعة في كيس جاف',
    ),
    (Bag.caseBag, 'Quick-dry towel', 'منشفة سريعة الجفاف'),
    (
      Bag.shared,
      'Food sealed against animals',
      'طعام محفوظ بعيدًا عن الحيوانات',
    ),
  ],
  Trip.work: [
    (Bag.day, 'Laptop and its charger', 'الحاسوب وشاحنه'),
    (Bag.day, 'Notebook and two pens', 'دفتر وقلمان'),
    (Bag.caseBag, 'One smart outfit, packed flat', 'طقم رسمي واحد مطوي مسطحًا'),
    (Bag.caseBag, 'Comfortable shoes for the evenings', 'حذاء مريح للمساء'),
    (Bag.shared, 'Printed documents you may need', 'مستندات مطبوعة قد تحتاجها'),
    (
      Bag.shared,
      'Adapter for the country you are visiting',
      'محوّل مقبس لبلد الوجهة',
    ),
    (Bag.day, 'Charging cable for the laptop bag', 'كابل شحن لحقيبة الحاسوب'),
    (
      Bag.caseBag,
      'Wrinkle-release spray, if you use it',
      'بخاخ إزالة تجاعيد إن كنتم تستخدمونه',
    ),
    (Bag.shared, 'Business cards or badge', 'بطاقات عمل أو بطاقة تعريف'),
  ],
  Trip.umrah: [
    (Bag.day, 'Small shoe bag', 'كيس صغير للحذاء'),
    (Bag.day, 'Unscented tissues', 'مناديل غير معطّرة'),
    (
      Bag.caseBag,
      'Ihram clothing or your chosen garments',
      'ملابس الإحرام أو الملابس التي اخترتها',
    ),
    (Bag.caseBag, 'Spare comfortable sandals', 'صندل مريح احتياطي'),
    (
      Bag.caseBag,
      'Unscented toiletries, if preferred',
      'أدوات نظافة غير معطّرة إن رغبت',
    ),
    (
      Bag.shared,
      'Meeting point and group contacts saved offline',
      'نقطة اللقاء وأرقام المجموعة محفوظة بلا إنترنت',
    ),
    (Bag.shared, 'Pouch for returning with gifts', 'كيس لأغراض وهدايا العودة'),
    (
      Bag.day,
      'Small prayer mat, if you carry one',
      'سجادة صلاة صغيرة إن كنتم تحملونها',
    ),
    (Bag.caseBag, 'Comfortable walking sandals', 'صندل مشي مريح'),
    (Bag.shared, 'Unscented soap and tissues', 'صابون ومناديل غير معطّرة'),
  ],
};
const conditionItems = <Condition, Entry>{
  Condition.rain: (
    Bag.day,
    'Packable rain jacket',
    'سترة مطر خفيفة قابلة للطي',
  ),
  Condition.heat: (
    Bag.day,
    'Refillable water bottle',
    'قارورة ماء قابلة للتعبئة',
  ),
  Condition.laundry: (Bag.shared, 'Small laundry kit', 'عدة غسيل صغيرة'),
};
const roomSweep = <Entry>[
  (
    Bag.shared,
    'Check wall sockets for chargers',
    'تفقد المقابس بحثًا عن الشواحن',
  ),
  (Bag.shared, 'Check bathroom hooks and shower', 'تفقد علّاقات الحمام والدش'),
  (
    Bag.shared,
    'Check drawers, safe and under beds',
    'تفقد الأدراج والخزنة وتحت الأسرّة',
  ),
  (
    Bag.shared,
    'Pick up anything left with the host or front desk',
    'استلم ما تركته مع المضيف أو مكتب الاستقبال',
  ),
];
