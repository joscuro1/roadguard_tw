const _names = <String, String>{
  '臺北': 'Taipei',
  '台北': 'Taipei',
  '新北': 'New Taipei',
  '桃園': 'Taoyuan',
  '新竹': 'Hsinchu',
  '苗栗': 'Miaoli',
  '台中': 'Taichung',
  '臺中': 'Taichung',
  '彰化': 'Changhua',
  '南投': 'Nantou',
  '雲林': 'Yunlin',
  '嘉義': 'Chiayi',
  '台南': 'Tainan',
  '臺南': 'Tainan',
  '高雄': 'Kaohsiung',
  '屏東': 'Pingtung',
  '宜蘭': 'Yilan',
  '花蓮': 'Hualien',
  '台東': 'Taitung',
  '臺東': 'Taitung',
  '基隆': 'Keelung',
  '中壢': 'Zhongli',
  '平鎮': 'Pingzhen',
  '楊梅': 'Yangmei',
  '蘆竹': 'Luzhu',
  '大園': 'Dayuan',
  '龜山': 'Guishan',
  '八德': 'Bade',
  '龍潭': 'Longtan',
  '大溪': 'Daxi',
  '觀音': 'Guanyin',
  '新屋': 'Xinwu',
  '經國': 'Jingguo',
  '延平': 'Yanping',
  '中山': 'Zhongshan',
  '中正': 'Zhongzheng',
  '忠孝': 'Zhongxiao',
  '仁愛': "Ren'ai",
  '信義': 'Xinyi',
  '和平': 'Heping',
  '民生': 'Minsheng',
  '民權': 'Minquan',
  '民族': 'Minzu',
  '復興': 'Fuxing',
  '中華': 'Zhonghua',
  '中興': 'Zhongxing',
  '建國': 'Jianguo',
  '光復': 'Guangfu',
  '文化': 'Wenhua',
  '大同': 'Datong',
  '博愛': "Bo'ai",
  '成功': 'Chenggong',
  '自強': 'Ziqiang',
  '新生': 'Xinsheng',
  '南京': 'Nanjing',
  '松江': 'Songjiang',
  '林森': 'Linsen',
  '南崗': 'Nangang',
  '東閔': 'Dongmin',
  '大明': 'Daming',
  '彰南': 'Zhangnan',
  '草溪': 'Caoxi',
  '新豐': 'Xinfeng',
  '永安': "Yong'an",
  '玉屏': 'Yuping',
  '南陽': 'Nanyang',
  '集鹿': 'Jilu',
  '太平': 'Taiping',
  '華陽': 'Huayang',
  '世賢': 'Shixian',
  '美源': 'Meiyuan',
  '興安': "Xing'an",
  '北港': 'Beigang',
  '埤竹': 'Pizhu',
  '義教': 'Yijiao',
  '東義': 'Dongyi',
  '湖子內': 'Huzinei',
  '環湖': 'Huanhu',
  '南湖': 'Nanhu',
  '南安': "Nan'an",
  '大覺': 'Dajue',
  '枋坪': 'Fangping',
  '名松': 'Mingsong',
  '敦福': 'Dunfu',
  '克明宮': 'Keming Temple',
};

const _sec = <String, String>{
  '一': '1',
  '二': '2',
  '三': '3',
  '四': '4',
  '五': '5',
  '六': '6',
  '七': '7',
  '八': '8',
  '九': '9',
  '十': '10',
};

String? roadToEn(String? zh) {
  if (zh == null) return null;
  var s = zh.trim();
  if (s.isEmpty) return null;
  final original = s;

  s = s.replaceAllMapped(RegExp(r'國道\s*(\d+)\s*號'), (m) => 'Natl. Fwy ${m[1]} ');
  s = s.replaceAllMapped(RegExp(r'[臺台]\s*(\d+)\s*([甲乙丙丁戊己庚辛]?)\s*線'), (m) {
    final x = m[2] ?? '';
    return 'Prov. Hwy ${m[1]}$x ';
  });
  s = s.replaceAllMapped(RegExp(r'(\d+)\s*線'), (m) => 'Hwy ${m[1]} ');
  s = s.replaceAll('快速道路', 'Expressway ');
  s = s.replaceAll('交流道', ' IC ');
  s = s.replaceAll('匝道', ' ramp ');
  s = s.replaceAll('高架', 'elevated ');
  s = s.replaceAll('北向', ' NB ');
  s = s.replaceAll('南向', ' SB ');
  s = s.replaceAll('東向', ' EB ');
  s = s.replaceAll('西向', ' WB ');
  s = s.replaceAll('雙向', ' both ways ');
  s = s.replaceAll('公里處', ' km ');
  s = s.replaceAll('公里', ' km ');
  s = s.replaceAll('至', '–');
  s = s.replaceAll('市', ' ');

  for (final e in _names.entries) {
    s = s.replaceAll(e.key, e.value);
  }

  s = s.replaceAllMapped(RegExp(r'([一二三四五六七八九十])段'), (m) => ' Sec. ${_sec[m[1]] ?? m[1]} ');
  s = s.replaceAllMapped(RegExp(r'([一二三四五六七八九十])路'), (m) => ' Rd ${_sec[m[1]] ?? m[1]} ');
  s = s.replaceAll('路口', ' Rd intersection ');
  s = s.replaceAll('大道', ' Blvd ');
  s = s.replaceAll('路', ' Rd ');
  s = s.replaceAll('街', ' St ');
  s = s.replaceAll('巷', ' Ln ');
  s = s.replaceAll('弄', ' Aly ');
  s = s.replaceAll('號前', ' ');
  s = s.replaceAll('號', ' No. ');
  s = s.replaceAll('口', ' intersection ');
  s = s.replaceAll('橋', ' Bridge ');
  s = s.replaceAllMapped(RegExp(r'與|及|、'), (_) => ' / ');
  s = s.replaceAllMapped(RegExp(r'[（(]'), (_) => ' (');
  s = s.replaceAllMapped(RegExp(r'[）)]'), (_) => ')');
  s = s.replaceAllMapped(RegExp(r'(Hwy \d+[甲乙丙丁戊己庚辛]?)\s+(\d)'), (m) => '${m[1]}, ${m[2]}');
  s = s.replaceAllMapped(RegExp(r'\s*/\s*'), (_) => ' / ');
  s = s.replaceAllMapped(RegExp(r'\s+'), (_) => ' ');
  s = s.replaceAllMapped(RegExp(r'\s+([,)])'), (m) => m[1]!);
  s = s.trim();
  s = s.replaceAll('Rd Rd', 'Rd');

  if (s.isEmpty || s == original) return null;
  return s;
}
