import 'package:flutter/foundation.dart';

/// Lightweight on-device localisation. The chosen language is stored in
/// SharedPreferences and rebuilds the app immediately through [language].
class AppStrings {
  AppStrings._() {
    language.value = _saved ?? 'en';
  }

  static final instance = AppStrings._();

  static const languages = <String, String>{
    'en': 'English',
    'hi': 'हिन्दी',
    'ta': 'தமிழ்',
    'te': 'తెలుగు',
    'bn': 'বাংলা',
    'mr': 'मराठी',
    'gu': 'ગુજરાતી',
    'ur': 'اردو',
  };

  final ValueNotifier<String> language = ValueNotifier<String>('en');
  String? _saved;

  void attachSaved(String? code) {
    if (code != null && languages.containsKey(code)) {
      _saved = code;
      language.value = code;
    }
  }

  Future<void> setLanguage(String code) async {
    if (!languages.containsKey(code)) return;
    _saved = code;
    language.value = code;
  }

  String get welcomeTitle => _t('welcomeTitle');
  String get welcomeBody => _t('welcomeBody');
  String get featuresTitle => _t('featuresTitle');
  String get featuresBody => _t('featuresBody');
  String get downloadFeature => _t('downloadFeature');
  String get browserFeature => _t('browserFeature');
  String get appsFeature => _t('appsFeature');
  String get languageTitle => _t('languageTitle');
  String get languageBody => _t('languageBody');
  String get setupTitle => _t('setupTitle');
  String get setupBody => _t('setupBody');
  String get step1 => _t('step1');
  String get step2 => _t('step2');
  String get step3 => _t('step3');
  String get step4 => _t('step4');
  String get step5 => _t('step5');
  String get grant => _t('grant');
  String get next => _t('next');
  String get back => _t('back');
  String get skip => _t('skip');
  String get finish => _t('finish');
  String get home => _t('home');
  String get browser => _t('browser');
  String get downloads => _t('downloads');
  String get library => _t('library');
  String get apps => _t('apps');
  String get settings => _t('settings');
  String get chooseLanguage => _t('chooseLanguage');
  String get setupRequiredHint => _t('setupRequiredHint');
  String get setupDoneHint => _t('setupDoneHint');

  String _t(String key) =>
      _strings[language.value]?[key] ?? _strings['en']![key] ?? key;
}

const Map<String, Map<String, String>> _strings = {
  'en': {
    'welcomeTitle': 'Everything in one place',
    'welcomeBody':
        'Browse the web, save videos for offline viewing and keep all your apps organised from one simple home.',
    'featuresTitle': 'Made for your everyday',
    'featuresBody': 'Fast downloads, a private browser and a clean launcher.',
    'downloadFeature': 'Download videos',
    'browserFeature': 'Browse privately',
    'appsFeature': 'Organise apps',
    'languageTitle': 'Choose your language',
    'languageBody': 'Pick the language you want the app to use.',
    'setupTitle': 'Set as your Home app',
    'setupBody': 'Follow these steps to make this app your default launcher.',
    'step1': 'Tap Grant permission',
    'step2': 'Choose __APP_LABEL_LOCKED__',
    'step3': 'Tap Set as default',
    'step4': 'Done - you are all set',
    'step5': 'Your new Home screen is ready',
    'grant': 'Grant permission',
    'next': 'Next',
    'back': 'Back',
    'skip': 'Skip',
    'finish': 'Finish',
    'home': 'Home',
    'browser': 'Browser',
    'downloads': 'Downloads',
    'library': 'Library',
    'apps': 'Apps',
    'settings': 'Settings',
    'chooseLanguage': 'Language',
    'setupRequiredHint': 'Set as default first, then continue.',
    'setupDoneHint': 'Home app set. You can continue.',
  },
  'hi': {
    'welcomeTitle': 'सब कुछ एक जगह',
    'welcomeBody':
        'वेब ब्राउज़ करें, वीडियो ऑफ़लाइन देखने के लिए सहेजें और अपने सभी ऐप्स एक ही होम से व्यवस्थित करें।',
    'featuresTitle': 'रोज़मर्रा के लिए',
    'featuresBody': 'तेज़ डाउनलोड, निजी ब्राउज़र और साफ़ लॉन्चर।',
    'downloadFeature': 'वीडियो डाउनलोड करें',
    'browserFeature': 'निजी रूप से ब्राउज़ करें',
    'appsFeature': 'ऐप्स व्यवस्थित करें',
    'languageTitle': 'अपनी भाषा चुनें',
    'languageBody': 'वह भाषा चुनें जिसमें ऐप चले।',
    'setupTitle': 'होम ऐप बनाएं',
    'setupBody': 'इस ऐप को डिफ़ॉल्ट लॉन्चर बनाने के लिए इन चरणों का पालन करें।',
    'step1': 'अनुमति दें पर टैप करें',
    'step2': '__APP_LABEL_LOCKED__ चुनें',
    'step3': 'डिफ़ॉल्ट सेट करें पर टैप करें',
    'step4': 'हो गया - सब तैयार',
    'step5': 'आपका नया होम स्क्रीन तैयार है',
    'grant': 'अनुमति दें',
    'next': 'आगे',
    'back': 'पीछे',
    'skip': 'छोड़ें',
    'finish': 'समाप्त',
    'home': 'होम',
    'browser': 'ब्राउज़र',
    'downloads': 'डाउनलोड',
    'library': 'लाइब्रेरी',
    'apps': 'ऐप्स',
    'settings': 'सेटिंग्स',
    'chooseLanguage': 'भाषा',
    'setupRequiredHint': 'पहले डिफ़ॉल्ट सेट करें, फिर आगे बढ़ें।',
    'setupDoneHint': 'होम ऐप सेट हो गया। अब आगे बढ़ें।',
  },
  'ta': {
    'welcomeTitle': 'அனைத்தும் ஒரே இடத்தில்',
    'welcomeBody':
        'இணையத்தை உலாவவும், வீடியோக்களை ஆஃப்லைனில் சேமிக்கவும், உங்கள் ஆப்ஸை ஒரே இடத்தில் ஒழுங்குபடுத்தவும்.',
    'featuresTitle': 'உங்கள் தினசரிக்காக',
    'featuresBody': 'விரைவான டவுன்லோட், தனிப்பட்ட உலாவி மற்றும் சுத்தமான லாட்சர்.',
    'downloadFeature': 'வீடியோ டவுன்லோட்',
    'browserFeature': 'தனிப்பட்ட உலாவல்',
    'appsFeature': 'ஆப்ஸை ஒழுங்குபடுத்து',
    'languageTitle': 'உங்கள் மொழியைத் தேர்வு செய்யுங்கள்',
    'languageBody': 'ஆப் பயன்படுத்த விரும்பும் மொழியைத் தேர்வு செய்யுங்கள்.',
    'setupTitle': 'உங்கள் ஹோம் ஆப் ஆக அமைக்க',
    'setupBody': 'இந்த ஆப்பை இயல்புநிலை லாட்சராக்க இந்தப் படிகளைப் பின்பற்றவும்.',
    'step1': 'அனுமதி வழங்கு என்பதைத் தட்டவும்',
    'step2': '__APP_LABEL_LOCKED__ என்பதைத் தேர்ந்தெடுக்கவும்',
    'step3': 'இயல்புநிலையாக அமை என்பதைத் தட்டவும்',
    'step4': 'முடிந்தது - அனைத்தும் தயார்',
    'step5': 'உங்கள் புதிய ஹோம் திரை தயார்',
    'grant': 'அனுமதி வழங்கு',
    'next': 'அடுத்து',
    'back': 'பின்',
    'skip': 'தவிர்',
    'finish': 'முடிக்க',
    'home': 'ஹோம்',
    'browser': 'உலாவி',
    'downloads': 'டவுன்லோட்கள்',
    'library': 'நூலகம்',
    'apps': 'ஆப்ஸ்',
    'settings': 'அமைப்புகள்',
    'chooseLanguage': 'மொழி',
    'setupRequiredHint': 'முதலில் இயல்புநிலையாக அமைக்கவும், பிறகு தொடரவும்.',
    'setupDoneHint': 'ஹோம் ஆப் அமைக்கப்பட்டது. தொடரலாம்.',
  },
  'te': {
    'welcomeTitle': 'అంతా ఒకే చోట',
    'welcomeBody':
        'వెబ్ బ్రౌజ్ చేయండి, వీడియోలను ఆఫ్\u200bలైన్ కోసం భద్రపరచండి, అన్ని యాప్\u200bలను ఒకే హోమ్ నుంచి నిర్వహించండి.',
    'featuresTitle': 'రోజువారీ కోసం',
    'featuresBody': 'వేగవంతమైన డౌన్\u200bలోడ్లు, ప్రైవేట్ బ్రౌజర్, చక్కని లాంచర్.',
    'downloadFeature': 'వీడియోలు డౌన్\u200bలోడ్ చేయి',
    'browserFeature': ' ప్రైవేట్\u200bగా బ్రౌజ్ చేయి',
    'appsFeature': 'యాప్\u200bలను నిర్వహించి',
    'languageTitle': 'మీ భాషను ఎంచుకోండి',
    'languageBody': 'యాప్ వాడాలనుకునే భాషను ఎంచుకోండి.',
    'setupTitle': 'హోమ్ యాప్\u200bగా సెట్ చేయి',
    'setupBody': 'ఈ యాప్\u200bను డిఫాల్ట్ లాంచర్\u200bగా చేయడానికి ఈ దశలు పాటించండి.',
    'step1': 'అనుమతి ఇవ్వు నొక్కండి',
    'step2': '__APP_LABEL_LOCKED__ ఎంచుకోండి',
    'step3': 'డిఫాల్ట్\u200bగా సెట్ చేయి నొక్కండి',
    'step4': 'పూర్తయింది - అన్నీ సిద్ధం',
    'step5': 'మీ కొత్త హోమ్ స్క్రీన్ సిద్ధంగా ఉంది',
    'grant': 'అనుమతి ఇవ్వు',
    'next': 'తదుపరి',
    'back': 'వెనుక',
    'skip': 'దాటవేయి',
    'finish': 'ముగించు',
    'home': 'హోమ్',
    'browser': 'బ్రౌజర్',
    'downloads': 'డౌన్\u200bలోడ్లు',
    'library': 'లైబ్రరీ',
    'apps': 'యాప్\u200bలు',
    'settings': 'సెట్టింగులు',
    'chooseLanguage': 'భాష',
    'setupRequiredHint': 'ముందు డిఫాల్ట్​గా సెట్ చేసి, ఆ తర్వాత కొనసాగండి.',
    'setupDoneHint': 'హోమ్ యాప్ సెట్ అయ్యింది. కొనసాగండి.',
  },
  'bn': {
    'welcomeTitle': 'সবকিছু এক জায়গায়',
    'welcomeBody':
        'ওয়েব ব্রাউজ করুন, অফলাইনের জন্য ভিডিও সংরক্ষণ করুন এবং সমস্ত অ্যাপ এক হোম থেকে পরিচালনা করুন।',
    'featuresTitle': 'দৈনন্দিনের জন্য',
    'featuresBody': 'দ্রুত ডাউনলোড, ব্যক্তিগত ব্রাউজার এবং পরিচ্ছন্ন লঞ্চার।',
    'downloadFeature': 'ভিডিও ডাউনলোড',
    'browserFeature': 'ব্যক্তিগত ব্রাউজিং',
    'appsFeature': 'অ্যাপ সাজানো',
    'languageTitle': 'আপনার ভাষা বেছে নিন',
    'languageBody': 'অ্যাপটিতে যে ভাষা ব্যবহার করবেন তা বেছে নিন।',
    'setupTitle': 'হোম অ্যাপ হিসেবে সেট করুন',
    'setupBody': 'এই অ্যাপটিকে ডিফল্ট লঞ্চার করতে এই ধাপগুলো অনুসরণ করুন।',
    'step1': 'অনুমতি দিন টিপুন',
    'step2': '__APP_LABEL_LOCKED__ বেছে নিন',
    'step3': 'ডিফল্ট হিসেবে সেট করুন',
    'step4': 'সম্পন্ন - সব প্রস্তুত',
    'step5': 'আপনার নতুন হোম স্ক্রিন প্রস্তুত',
    'grant': 'অনুমতি দিন',
    'next': 'পরবর্তী',
    'back': 'পেছনে',
    'skip': 'এড়িয়ে যান',
    'finish': 'শেষ',
    'home': 'হোম',
    'browser': 'ব্রাউজার',
    'downloads': 'ডাউনলোড',
    'library': 'লাইব্রেরি',
    'apps': 'অ্যাপস',
    'settings': 'সেটিংস',
    'chooseLanguage': 'ভাষা',
    'setupRequiredHint': 'প্রথমে ডিফল্ট সেট করুন, তারপর চালিয়ে যান।',
    'setupDoneHint': 'হোম অ্যাপ সেট হয়েছে। এখন চালিয়ে যান।',
  },
  'mr': {
    'welcomeTitle': 'सर्व काही एकाच ठिकाणी',
    'welcomeBody':
        'वेब ब्राउज़ करा, व्हिडिओ ऑफलाइनसाठी जतन करा आणि सर्व अ\u200bॅप्स एकाच होमवर व्यवस्थित करा.',
    'featuresTitle': 'रोजच्या वापरासाठी',
    'featuresBody': 'जलद डाउनलोड, खाजगी ब्राउज़र आणि स्वच्छ लॉन्चर.',
    'downloadFeature': 'व्हिडिओ डाउनलोड करा',
    'browserFeature': 'खाजगी ब्राउज़िंग',
    'appsFeature': 'अ\u200bॅप्स व्यवस्थित करा',
    'languageTitle': 'आपली भाषा निवडा',
    'languageBody': 'अ\u200bॅप वापरण्याची भाषा निवडा.',
    'setupTitle': 'होम अ\u200bॅप म्हणून सेट करा',
    'setupBody': 'हा अ\u200bॅप डिफॉल्ट लॉन्चर करण्यासाठी या पायऱ्या पाळा.',
    'step1': 'परवानगी द्या वर टॅप करा',
    'step2': '__APP_LABEL_LOCKED__ निवडा',
    'step3': 'डिफॉल्ट म्हणून सेट करा',
    'step4': 'झाले - सर्व तयार',
    'step5': 'तुमचा नवीन होम स्क्रीन तयार आहे',
    'grant': 'परवानगी द्या',
    'next': 'पुढे',
    'back': 'मागे',
    'skip': 'वगळा',
    'finish': 'पूर्ण',
    'home': 'होम',
    'browser': 'ब्राउज़र',
    'downloads': 'डाउनलोड',
    'library': 'लायब्ररी',
    'apps': 'अ\u200bॅप्स',
    'settings': 'सेटिंग्ज',
    'chooseLanguage': 'भाषा',
    'setupRequiredHint': 'प्रथम डिफॉल्ट सेट करा, नंतर पुढे जा.',
    'setupDoneHint': 'होम अ​ॅप सेट झाला. आता पुढे जा.',
  },
  'gu': {
    'welcomeTitle': 'બધું એક જ જગ્યાએ',
    'welcomeBody':
        'વેબ બ્રાઉઝ કરો, વિડિઓઝ ઑફલાઈન સાચવો અને બધા એપ્સ એક જ હોમથી ગોઠવો.',
    'featuresTitle': 'રોજિંદા માટે',
    'featuresBody': 'ઝડપી ડાઉનલોડ, ખાનગી બ્રાઉઝર અને સ્વચ્છ લોન્ચર.',
    'downloadFeature': 'વિડિઓ ડાઉનલોડ',
    'browserFeature': 'ખાનગી બ્રાઉઝિંગ',
    'appsFeature': 'એપ્સ ગોઠવો',
    'languageTitle': 'તમારી ભાષા પસંદ કરો',
    'languageBody': 'એપમાં વાપરવાની ભાષા પસંદ કરો.',
    'setupTitle': 'હોમ એપ તરીકે સેટ કરો',
    'setupBody': 'આ એપને ડિફૉલ્ટ લોન્ચર બનાવવા આ પગલાં અનુસરો.',
    'step1': 'પરવાનગી આપો દબાવો',
    'step2': '__APP_LABEL_LOCKED__ પસંદ કરો',
    'step3': 'ડિફૉલ્ટ તરીકે સેટ કરો',
    'step4': 'થઈ ગયું - બધું તૈયાર',
    'step5': 'તમારી નવી હોમ સ્ક્રીન તૈયાર છે',
    'grant': 'પરવાનગી આપો',
    'next': 'આગળ',
    'back': 'પાછળ',
    'skip': 'છોડો',
    'finish': 'પૂરું',
    'home': 'હોમ',
    'browser': 'બ્રાઉઝર',
    'downloads': 'ડાઉનલોડ્સ',
    'library': 'લાઇબ્રેરી',
    'apps': 'એપ્સ',
    'settings': 'સેટિંગ્સ',
    'chooseLanguage': 'ભાષા',
    'setupRequiredHint': 'પહેલા ડિફોલ્ટ સેટ કરો, પછી આગળ વધો.',
    'setupDoneHint': 'હોમ એપ સેટ થઈ ગઈ. હવે આગળ વધો.',
  },
  'ur': {
    'welcomeTitle': 'سب کچھ ایک جگہ',
    'welcomeBody':
        'ویب براؤز کریں، ویڈیوز آف لائن کے لیے محفوظ کریں اور تمام ایپس ایک ہوم سے ترتیب دیں۔',
    'featuresTitle': 'روزمرہ کے لیے',
    'featuresBody': 'تیز ڈاؤن لوڈ، نجی براؤزر اور صاف لانچر۔',
    'downloadFeature': 'ویڈیو ڈاؤن لوڈ کریں',
    'browserFeature': 'نجی براؤزنگ',
    'appsFeature': 'ایپس ترتیب دیں',
    'languageTitle': 'اپنی زبان منتخب کریں',
    'languageBody': 'ایپ میں استعمال ہونے والی زبان منتخب کریں۔',
    'setupTitle': 'ہوم ایپ کے طور پر سیٹ کریں',
    'setupBody': 'اس ایپ کو ڈیفالٹ لانچر بنانے کے لیے ان اقدامات پر عمل کریں۔',
    'step1': 'اجازت دیں پر ٹیپ کریں',
    'step2': '__APP_LABEL_LOCKED__ منتخب کریں',
    'step3': 'ڈیفالٹ کے طور پر سیٹ کریں',
    'step4': 'ہو گیا - سب تیار',
    'step5': 'آپ کی نیوی ہوم اسکرین تیار ہے',
    'grant': 'اجازت دیں',
    'next': 'اگلا',
    'back': 'واپس',
    'skip': 'چھوڑیں',
    'finish': 'ختم',
    'home': 'ہوم',
    'browser': 'براؤزر',
    'downloads': 'ڈاؤن لوڈز',
    'library': 'لائبریری',
    'apps': 'ایپس',
    'settings': 'سیٹنگز',
    'chooseLanguage': 'زبان',
    'setupRequiredHint': 'پہلے بطورِ ڈیفالٹ سیٹ کریں، پھر جاری رکھیں۔',
    'setupDoneHint': 'ہوم ایپ سیٹ ہو گئی۔ اب جاری رکھیں۔',
  },
};
