import '../../core/theme/frame_catalog.dart';
import 'package:mafia_radical/data/avatar_catalog.dart';

enum StoreCategory { avatar, frame, sticker, gif, tombstone }

enum StoreCurrency { coins, diamonds }

class StoreItem {
  final String id;
  final StoreCategory category;
  final String nameFa;
  final int price;
  final String assetPath;
  final StoreCurrency currency;
  const StoreItem({
    required this.id,
    required this.category,
    required this.nameFa,
    required this.price,
    required this.assetPath,
    this.currency = StoreCurrency.diamonds,
  });
}

class StoreItems {
  static final List<StoreItem> avatars = List.generate(
    kAvatarCatalog.length,
    (i) => StoreItem(
      id: 'av${(i + 1).toString().padLeft(2, '0')}',
      category: StoreCategory.avatar,
      nameFa: 'آواتار ${i + 1}',
      price: kAvatarCatalog[i].price,
      assetPath: kAvatarCatalog[i].asset,
      currency: StoreCurrency.coins,
    ),
  );

  static final List<StoreItem> frames = FrameCatalogPng.all
      .map((frame) => StoreItem(
            id: frame.id,
            category: StoreCategory.frame,
            nameFa: frame.nameFa,
            price: frame.price,
            assetPath: frame.assetPath,
            currency: StoreCurrency.diamonds,
          ))
      .toList()
    ..sort((a, b) {
      final priceOrder = a.price.compareTo(b.price);
      return priceOrder != 0 ? priceOrder : a.id.compareTo(b.id);
    });

  // برای اضافه کردن آیتم جدید، فقط یک StoreItem به این لیست‌ها اضافه کن.
  static final List<StoreItem> stickers = <StoreItem>[
    StoreItem(id: 'sa01', category: StoreCategory.sticker, nameFa: 'با من میگیری؟', price: 1500, assetPath: 'assets/stickers/set_1/sticker_01.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa02', category: StoreCategory.sticker, nameFa: 'صدات نمیاد', price: 1500, assetPath: 'assets/stickers/set_1/sticker_02.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa03', category: StoreCategory.sticker, nameFa: 'داره جک میگه', price: 1500, assetPath: 'assets/stickers/set_1/sticker_03.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa04', category: StoreCategory.sticker, nameFa: 'صددرصد مافیایی', price: 1500, assetPath: 'assets/stickers/set_1/sticker_04.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa05', category: StoreCategory.sticker, nameFa: 'باهاش چشمم باز کردی', price: 1500, assetPath: 'assets/stickers/set_1/sticker_05.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa06', category: StoreCategory.sticker, nameFa: 'خیلی شوی', price: 1500, assetPath: 'assets/stickers/set_1/sticker_06.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa07', category: StoreCategory.sticker, nameFa: 'کلس کردی باز', price: 1500, assetPath: 'assets/stickers/set_1/sticker_07.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa08', category: StoreCategory.sticker, nameFa: 'برو به درک', price: 1500, assetPath: 'assets/stickers/set_1/sticker_08.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa09', category: StoreCategory.sticker, nameFa: 'حق با توئه', price: 1500, assetPath: 'assets/stickers/set_1/sticker_09.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa10', category: StoreCategory.sticker, nameFa: 'عالیه', price: 1500, assetPath: 'assets/stickers/set_1/sticker_10.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa11', category: StoreCategory.sticker, nameFa: 'رفاقت مهمه', price: 1500, assetPath: 'assets/stickers/set_1/sticker_11.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa12', category: StoreCategory.sticker, nameFa: 'سکوت کن', price: 1500, assetPath: 'assets/stickers/set_1/sticker_12.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa13', category: StoreCategory.sticker, nameFa: 'ملکه بازی', price: 1500, assetPath: 'assets/stickers/set_1/sticker_13.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa14', category: StoreCategory.sticker, nameFa: 'عقلم میگه برو جلو', price: 1500, assetPath: 'assets/stickers/set_1/sticker_14.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa15', category: StoreCategory.sticker, nameFa: 'شک دارم', price: 1500, assetPath: 'assets/stickers/set_1/sticker_15.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa16', category: StoreCategory.sticker, nameFa: 'فکر کن', price: 1500, assetPath: 'assets/stickers/set_1/sticker_16.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa17', category: StoreCategory.sticker, nameFa: 'تک‌تیرانداز', price: 1500, assetPath: 'assets/stickers/set_1/sticker_17.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa18', category: StoreCategory.sticker, nameFa: 'مامور مخفی', price: 1500, assetPath: 'assets/stickers/set_1/sticker_18.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa19', category: StoreCategory.sticker, nameFa: 'به سلامتی', price: 1500, assetPath: 'assets/stickers/set_1/sticker_19.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa20', category: StoreCategory.sticker, nameFa: 'بازی ادامه داره', price: 1500, assetPath: 'assets/stickers/set_1/sticker_20.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa21', category: StoreCategory.sticker, nameFa: 'مراقب باش', price: 1500, assetPath: 'assets/stickers/set_1/sticker_21.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa22', category: StoreCategory.sticker, nameFa: 'من نمی‌دونم', price: 1500, assetPath: 'assets/stickers/set_1/sticker_22.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa23', category: StoreCategory.sticker, nameFa: 'تایید می‌کنم', price: 1500, assetPath: 'assets/stickers/set_1/sticker_23.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa24', category: StoreCategory.sticker, nameFa: 'کلاغ پرواز کرد', price: 1500, assetPath: 'assets/stickers/set_1/sticker_24.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa25', category: StoreCategory.sticker, nameFa: 'بزن بریم', price: 1500, assetPath: 'assets/stickers/set_1/sticker_25.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa26', category: StoreCategory.sticker, nameFa: 'شب بخیر', price: 1500, assetPath: 'assets/stickers/set_1/sticker_26.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa27', category: StoreCategory.sticker, nameFa: 'فقط ما', price: 1500, assetPath: 'assets/stickers/set_1/sticker_27.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa28', category: StoreCategory.sticker, nameFa: 'دلم شکسته', price: 1500, assetPath: 'assets/stickers/set_1/sticker_28.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa29', category: StoreCategory.sticker, nameFa: 'بزن کنار', price: 1500, assetPath: 'assets/stickers/set_1/sticker_29.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa30', category: StoreCategory.sticker, nameFa: 'دست نگه‌دار', price: 1500, assetPath: 'assets/stickers/set_1/sticker_30.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa31', category: StoreCategory.sticker, nameFa: 'پادشاه بازی', price: 1500, assetPath: 'assets/stickers/set_1/sticker_31.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa32', category: StoreCategory.sticker, nameFa: 'بیا حرف بزن', price: 1500, assetPath: 'assets/stickers/set_1/sticker_32.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa33', category: StoreCategory.sticker, nameFa: 'مطمئنم', price: 1500, assetPath: 'assets/stickers/set_1/sticker_33.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sa34', category: StoreCategory.sticker, nameFa: 'هم شکه هم الماس', price: 1500, assetPath: 'assets/stickers/set_1/sticker_34.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb01', category: StoreCategory.sticker, nameFa: 'خوب بازی کن', price: 1500, assetPath: 'assets/stickers/set_2/sticker_01.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb02', category: StoreCategory.sticker, nameFa: 'حرف درست', price: 1500, assetPath: 'assets/stickers/set_2/sticker_02.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb03', category: StoreCategory.sticker, nameFa: 'گرگ درون', price: 1500, assetPath: 'assets/stickers/set_2/sticker_03.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb04', category: StoreCategory.sticker, nameFa: 'بزن بریم', price: 1500, assetPath: 'assets/stickers/set_2/sticker_04.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb05', category: StoreCategory.sticker, nameFa: 'پادشاه بازی', price: 1500, assetPath: 'assets/stickers/set_2/sticker_05.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb06', category: StoreCategory.sticker, nameFa: 'کافیه', price: 1500, assetPath: 'assets/stickers/set_2/sticker_06.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb07', category: StoreCategory.sticker, nameFa: 'مواظب باش', price: 1500, assetPath: 'assets/stickers/set_2/sticker_07.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb08', category: StoreCategory.sticker, nameFa: 'پول حرف میزنه', price: 1500, assetPath: 'assets/stickers/set_2/sticker_08.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb09', category: StoreCategory.sticker, nameFa: 'خوش‌شانس', price: 1500, assetPath: 'assets/stickers/set_2/sticker_09.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb10', category: StoreCategory.sticker, nameFa: 'بلف نزن', price: 1500, assetPath: 'assets/stickers/set_2/sticker_10.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb11', category: StoreCategory.sticker, nameFa: 'سکوت', price: 1500, assetPath: 'assets/stickers/set_2/sticker_11.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb12', category: StoreCategory.sticker, nameFa: 'اینو جدی بگیر', price: 1500, assetPath: 'assets/stickers/set_2/sticker_12.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb13', category: StoreCategory.sticker, nameFa: 'فکر کن', price: 1500, assetPath: 'assets/stickers/set_2/sticker_13.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb14', category: StoreCategory.sticker, nameFa: 'شب می‌رسد', price: 1500, assetPath: 'assets/stickers/set_2/sticker_14.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb15', category: StoreCategory.sticker, nameFa: 'عالیه', price: 1500, assetPath: 'assets/stickers/set_2/sticker_15.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb16', category: StoreCategory.sticker, nameFa: 'ساکت باش', price: 1500, assetPath: 'assets/stickers/set_2/sticker_16.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb17', category: StoreCategory.sticker, nameFa: 'مراقب باش', price: 1500, assetPath: 'assets/stickers/set_2/sticker_17.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb18', category: StoreCategory.sticker, nameFa: 'دلم شکسته', price: 1500, assetPath: 'assets/stickers/set_2/sticker_18.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb19', category: StoreCategory.sticker, nameFa: 'به‌تم', price: 1500, assetPath: 'assets/stickers/set_2/sticker_19.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb20', category: StoreCategory.sticker, nameFa: 'شروع کن', price: 1500, assetPath: 'assets/stickers/set_2/sticker_20.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb21', category: StoreCategory.sticker, nameFa: 'خخخ', price: 1500, assetPath: 'assets/stickers/set_2/sticker_21.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb22', category: StoreCategory.sticker, nameFa: 'مطمئنم', price: 1500, assetPath: 'assets/stickers/set_2/sticker_22.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb23', category: StoreCategory.sticker, nameFa: 'هدف', price: 1500, assetPath: 'assets/stickers/set_2/sticker_23.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb24', category: StoreCategory.sticker, nameFa: 'تارگت شدی', price: 1500, assetPath: 'assets/stickers/set_2/sticker_24.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb25', category: StoreCategory.sticker, nameFa: 'بیا اینجا', price: 1500, assetPath: 'assets/stickers/set_2/sticker_25.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb26', category: StoreCategory.sticker, nameFa: 'شک دارم', price: 1500, assetPath: 'assets/stickers/set_2/sticker_26.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb27', category: StoreCategory.sticker, nameFa: 'بفرما', price: 1500, assetPath: 'assets/stickers/set_2/sticker_27.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb28', category: StoreCategory.sticker, nameFa: 'بازنشینی', price: 1500, assetPath: 'assets/stickers/set_2/sticker_28.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb29', category: StoreCategory.sticker, nameFa: 'بازی تمومه', price: 1500, assetPath: 'assets/stickers/set_2/sticker_29.png', currency: StoreCurrency.coins),
    StoreItem(id: 'sb30', category: StoreCategory.sticker, nameFa: 'افسانه‌ای', price: 1500, assetPath: 'assets/stickers/set_2/sticker_30.png', currency: StoreCurrency.coins),
  ];
  static final List<StoreItem> gifs = <StoreItem>[];
  static final List<StoreItem> tombstones = <StoreItem>[
    StoreItem(id: 'ts01', category: StoreCategory.tombstone, nameFa: 'رفتی… اما فراموش نمی‌شوی', price: 8000, assetPath: 'assets/tombstones/tomb_01.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts02', category: StoreCategory.tombstone, nameFa: 'یک نام، یک تاریخ', price: 9000, assetPath: 'assets/tombstones/tomb_02.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts03', category: StoreCategory.tombstone, nameFa: 'ما همیشه زنده‌ایم', price: 10000, assetPath: 'assets/tombstones/tomb_03.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts04', category: StoreCategory.tombstone, nameFa: 'سکوت سنگین‌تر از حرف‌هاست', price: 11000, assetPath: 'assets/tombstones/tomb_04.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts05', category: StoreCategory.tombstone, nameFa: 'گذشتگان همیشه زنده‌اند', price: 12000, assetPath: 'assets/tombstones/tomb_05.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts06', category: StoreCategory.tombstone, nameFa: 'حکایت ما ادامه دارد', price: 14000, assetPath: 'assets/tombstones/tomb_06.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts07', category: StoreCategory.tombstone, nameFa: 'پایان، فقط یک شروع است', price: 16000, assetPath: 'assets/tombstones/tomb_07.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts08', category: StoreCategory.tombstone, nameFa: 'وفاداری تا آخرین نفس', price: 18000, assetPath: 'assets/tombstones/tomb_08.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts09', category: StoreCategory.tombstone, nameFa: 'شیران هرگز نمی‌میرند', price: 20000, assetPath: 'assets/tombstones/tomb_09.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts10', category: StoreCategory.tombstone, nameFa: 'بازی تمام نشده', price: 22000, assetPath: 'assets/tombstones/tomb_10.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts11', category: StoreCategory.tombstone, nameFa: 'دل‌های بزرگ', price: 25000, assetPath: 'assets/tombstones/tomb_11.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts12', category: StoreCategory.tombstone, nameFa: 'مردان واقعی', price: 28000, assetPath: 'assets/tombstones/tomb_12.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts13', category: StoreCategory.tombstone, nameFa: 'خون، تعهد، مافیا', price: 31000, assetPath: 'assets/tombstones/tomb_13.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts14', category: StoreCategory.tombstone, nameFa: 'تا ابد در داستان', price: 34000, assetPath: 'assets/tombstones/tomb_14.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts15', category: StoreCategory.tombstone, nameFa: 'پادشاهان نمی‌میرند', price: 37000, assetPath: 'assets/tombstones/tomb_15.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts16', category: StoreCategory.tombstone, nameFa: 'یک افسانه برای همیشه', price: 40000, assetPath: 'assets/tombstones/tomb_16.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts17', category: StoreCategory.tombstone, nameFa: 'عشق، خیانت و مافیا', price: 43000, assetPath: 'assets/tombstones/tomb_17.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts18', category: StoreCategory.tombstone, nameFa: 'قدرت هرگز نمی‌میرد', price: 46000, assetPath: 'assets/tombstones/tomb_18.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts19', category: StoreCategory.tombstone, nameFa: 'داستان ما ادامه دارد', price: 48000, assetPath: 'assets/tombstones/tomb_19.png', currency: StoreCurrency.coins),
    StoreItem(id: 'ts20', category: StoreCategory.tombstone, nameFa: 'افسانه‌ها پایان ندارند', price: 50000, assetPath: 'assets/tombstones/tomb_20.png', currency: StoreCurrency.coins),
  ];

  static List<StoreItem> of(StoreCategory c) {
    switch (c) {
      case StoreCategory.avatar:
        return avatars;
      case StoreCategory.frame:
        return frames;
      case StoreCategory.sticker:
        return stickers;
      case StoreCategory.gif:
        return gifs;
      case StoreCategory.tombstone:
        return tombstones;
    }
  }
}
