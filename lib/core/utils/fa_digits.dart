String faDigits(Object? v) => '$v'.replaceAllMapped(
    RegExp('[0-9]'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);
