import Foundation

/// Simplified Chinese names by IATA code, as mainland airports write them. A name is five characters
/// at most, the width of the column on the badge. firmware/tools/make_han.py draws every character
/// used here into the badge's font: after adding a new one, run it and flash the badge.
enum Chinese {
    static let airports = table("""
        PEK 北京首都 PKX 北京大兴 TSN 天津 SJW 石家庄 HDG 邯郸 BPE 秦皇岛 TVS 唐山 ZQZ 张家口 CDE 承德 XNT 邢台
        TYN 太原 DAT 大同 CIH 长治 YCU 运城 LLV 吕梁 LFQ 临汾 WUT 五台山 SZH 朔州
        HET 呼和浩特 BAV 包头 CIF 赤峰 DSN 鄂尔多斯 TGO 通辽 HLD 海拉尔 NZH 满洲里 XIL 锡林浩特 WUA 乌海 HLH 乌兰浩特
        RLK 巴彦淖尔 ERL 二连浩特 UCB 乌兰察布 AXF 阿拉善左旗 RHT 阿拉善右旗 EJN 额济纳旗 YIE 阿尔山 HUO 霍林郭勒 NZL 扎兰屯
        SHE 沈阳 DLC 大连 DDG 丹东 JNZ 锦州 CHG 朝阳 AOG 鞍山 YKH 营口 CNI 长海
        CGQ 长春 YNJ 延吉 NBS 长白山 TNH 通化 DBC 白城 YSQ 松原
        HRB 哈尔滨 NDG 齐齐哈尔 MDG 牡丹江 JMU 佳木斯 HEK 黑河 DQA 大庆 LDS 伊春 JXA 鸡西 JGD 加格达奇 OHE 漠河 FYJ 抚远 JSJ 建三江 DTU 五大连池 HSF 绥芬河
        SHA 上海虹桥 PVG 上海浦东
        NKG 南京 WUX 无锡 CZX 常州 NTG 南通 XUZ 徐州 LYG 连云港 HIA 淮安 YNZ 盐城 YTY 扬州泰州
        HGH 杭州 NGB 宁波 WNZ 温州 YIW 义乌 HYN 台州 HSN 舟山 JUZ 衢州 LIJ 丽水 JNH 嘉兴
        HFE 合肥 TXN 黄山 AQG 安庆 FUG 阜阳 JUH 池州九华山 WHA 芜湖宣州 BFY 蚌埠 BZJ 亳州
        FOC 福州 XMN 厦门 JJN 泉州 WUS 武夷山 LCX 连城 SQJ 三明
        KHN 南昌 KOW 赣州 JDZ 景德镇 JIU 九江 JGS 井冈山 YIC 宜春 SQD 上饶 JRJ 瑞金
        TNA 济南 TAO 青岛 YNT 烟台 WEH 威海 LYI 临沂 JNG 济宁 WEF 潍坊 DOY 东营 RIZ 日照 HZA 菏泽 ZZH 枣庄
        CGO 郑州 LYA 洛阳 NNY 南阳 XAI 信阳 HQQ 安阳
        WUH 武汉 YIH 宜昌 XFN 襄阳 ENH 恩施 WDS 十堰 HPG 神农架 SHS 荆州 EHU 鄂州
        CSX 长沙 DYG 张家界 CGD 常德 HNY 衡阳 LLF 永州 HJJ 怀化 YYA 岳阳 WGN 武冈 HCZ 郴州 DXJ 湘西
        CAN 广州 SZX 深圳 ZUH 珠海 SWA 揭阳潮汕 ZHA 湛江 HUZ 惠州 MXZ 梅州 FUO 佛山 HSC 韶关
        NNG 南宁 KWL 桂林 BHY 北海 LZH 柳州 WUZ 梧州 AEB 百色 HCJ 河池 YLX 玉林
        HAK 海口 SYX 三亚 BAR 琼海 XYI 三沙
        CKG 重庆 WXN 万州 JIQ 黔江 CQW 武隆 WSK 巫山
        CTU 成都双流 TFU 成都天府 MIG 绵阳 JZH 九寨沟 YBP 宜宾 LZO 泸州 XIC 西昌 NAO 南充 DZH 达州 PZI 攀枝花 GYS 广元 BZX 巴中 LZG 阆中
        KGT 康定 DCY 稻城 AHJ 阿坝 GZG 甘孜 LSG 乐山
        KWE 贵阳 ZYI 遵义新舟 WMT 遵义茅台 TEN 铜仁 DEJ 德江 ACX 兴义 AVA 安顺 BFJ 毕节 LPF 六盘水 HZH 黎平 LLB 荔波 KJH 凯里 WNJ 威宁
        KMG 昆明 LJG 丽江 JHG 西双版纳 DLU 大理 DIG 香格里拉 LUM 芒市 TCZ 腾冲 BSD 保山 SYM 普洱 LNJ 临沧 ZAT 昭通 WNH 文山 NLH 泸沽湖 CWJ 沧源 JMJ 澜沧 HMZ 蒙自
        LXA 拉萨 LZY 林芝 BPX 昌都 NGQ 阿里 RKZ 日喀则 DDR 定日 LGZ 隆子 APJ 普兰
        XIY 西安 UYN 榆林 ENY 延安 HZG 汉中 AKA 安康
        LHW 兰州 DNH 敦煌 JGN 嘉峪关 IQN 庆阳 THQ 天水 YZY 张掖 JIC 金昌 GXH 夏河 LNL 陇南
        XNN 西宁 GOQ 格尔木 YUS 玉树 HXD 德令哈 GMQ 果洛 HTT 茫崖 HBQ 祁连 HNG 共和
        INC 银川 ZHY 中卫 GYU 固原
        URC 乌鲁木齐 KHG 喀什 YIN 伊宁 KRL 库尔勒 AKU 阿克苏 HTN 和田 HMI 哈密 AAT 阿勒泰 KRY 克拉玛依 KJI 喀纳斯 TLQ 吐鲁番 KCA 库车 BPL 博乐
        TCG 塔城 NLT 那拉提 FYN 富蕴 IQM 且末 SHF 石河子 QSZ 莎车 RQA 若羌 TWC 图木舒克 YTW 于田 ACF 阿拉尔 ZFL 昭苏 HQL 塔什库尔干 JBK 奇台 DHH 巴里坤 LTJ 轮台 HJB 巴音布鲁克
        HKG 香港 MFM 澳门 TPE 台北桃园 TSA 台北松山 KHH 高雄 RMQ 台中 TNN 台南 HUN 花莲 TTT 台东 MZG 马公 KNH 金门 LZN 马祖

        ICN 首尔仁川 GMP 首尔金浦 PUS 釜山 CJU 济州 TAE 大邱 CJJ 清州 MWX 务安 YNY 襄阳 KWJ 光州 FNJ 平壤
        NRT 东京成田 HND 东京羽田 KIX 大阪关西 ITM 大阪伊丹 UKB 神户 NGO 名古屋 CTS 札幌 FUK 福冈 OKA 冲绳 KOJ 鹿儿岛 KMJ 熊本 NGS 长崎 OIT 大分 KMI 宫崎 HSG 佐贺 KKJ 北九州
        HIJ 广岛 OKJ 冈山 TAK 高松 MYJ 松山 TKS 德岛 KCZ 高知 YGJ 米子 TTJ 鸟取 IZO 出云 FSZ 静冈 KMQ 小松 TOY 富山 KIJ 新潟 IBR 茨城 SDJ 仙台 AOJ 青森 AXT 秋田 HNA 花卷 FKS 福岛
        HKD 函馆 AKJ 旭川 ISG 石垣 SHI 宫古 MMJ 松本
        UBN 乌兰巴托 ULN 乌兰巴托 VVO 海参崴 KHV 伯力 IKT 伊尔库茨克 UUS 南萨哈林 YKS 雅库茨克 UUD 乌兰乌德 OVB 新西伯利亚 KJA 克拉斯诺 SVX 叶卡捷琳堡 KZN 喀山
        SVO 莫斯科 DME 莫斯科 VKO 莫斯科 LED 圣彼得堡
        ALA 阿拉木图 NQZ 阿斯塔纳 TSE 阿斯塔纳 CIT 奇姆肯特 GUW 阿特劳 SCO 阿克套 TAS 塔什干 SKD 撒马尔罕 BHK 布哈拉 FRU 比什凯克 BSZ 比什凯克 OSS 奥什 DYU 杜尚别 LBD 苦盏 ASB 阿什哈巴德
        GYD 巴库 TBS 第比利斯 EVN 埃里温
        SIN 新加坡 KUL 吉隆坡 SZB 梳邦 PEN 槟城 BKI 亚庇 KCH 古晋 JHB 新山 LGK 兰卡威 MYY 美里 BWN 斯里巴加湾
        BKK 曼谷 DMK 曼谷廊曼 HKT 普吉 CNX 清迈 CEI 清莱 USM 苏梅 KBV 甲米 HDY 合艾 UTP 芭堤雅 UTH 乌隆
        SGN 胡志明市 HAN 河内 DAD 岘港 CXR 芽庄 PQC 富国岛 HPH 海防 VCA 芹苴 DLI 大叻 HUI 顺化
        KTI 金边 PNH 金边 SAI 暹粒 REP 暹粒 KOS 西港 VTE 万象 LPQ 琅勃拉邦 PKZ 巴色 RGN 仰光 MDL 曼德勒 NYT 内比都
        CGK 雅加达 DPS 巴厘岛 SUB 泗水 KNO 棉兰 UPG 望加锡 YIA 日惹 MDC 美娜多 BTH 巴淡岛 LOP 龙目岛
        MNL 马尼拉 CEB 宿务 CRK 克拉克 KLO 长滩岛 MPH 长滩岛 DVO 达沃 PPS 公主港 TAG 薄荷岛 ILO 伊洛伊洛
        DEL 德里 BOM 孟买 BLR 班加罗尔 CCU 加尔各答 MAA 金奈 HYD 海得拉巴 COK 科钦 AMD 艾哈迈达 GOI 果阿 GOX 果阿
        DAC 达卡 CGP 吉大港 KTM 加德满都 PKR 博卡拉 PBH 帕罗 CMB 科伦坡 HRI 汉班托塔 MLE 马累 ISB 伊斯兰堡 KHI 卡拉奇 LHE 拉合尔 KBL 喀布尔

        DXB 迪拜 DWC 迪拜 AUH 阿布扎比 SHJ 沙迦 RKT 哈伊马角 DOH 多哈 KWI 科威特 BAH 巴林 MCT 马斯喀特 RUH 利雅得 JED 吉达 DMM 达曼 MED 麦地那
        IKA 德黑兰 THR 德黑兰 BGW 巴格达 EBL 埃尔比勒 AMM 安曼 BEY 贝鲁特 TLV 特拉维夫 IST 伊斯坦布尔 SAW 伊斯坦布尔 ESB 安卡拉 AYT 安塔利亚 ADB 伊兹密尔
        CAI 开罗 SPX 开罗 HBE 亚历山大 SSH 沙姆沙伊赫 HRG 赫尔格达 ADD 亚的斯 NBO 内罗毕 DAR 达累斯 ZNZ 桑给巴尔 EBB 恩德培 KGL 基加利 JIB 吉布提 KRT 喀土穆
        JNB 约翰内斯堡 CPT 开普敦 DUR 德班 HRE 哈拉雷 LUN 卢萨卡 MPM 马普托 LAD 卢安达 NBJ 卢安达 WDH 温得和克 GBE 哈博罗内 TNR 塔那那利佛 MRU 毛里求斯 SEZ 塞舌尔 RUN 留尼汪
        LOS 拉各斯 ABV 阿布贾 ACC 阿克拉 ABJ 阿比让 DSS 达喀尔 CMN 卡萨布兰卡 RAK 马拉喀什 ALG 阿尔及尔 TUN 突尼斯 FIH 金沙萨 DLA 杜阿拉

        LHR 伦敦 LGW 伦敦 STN 伦敦 LTN 伦敦 LCY 伦敦 MAN 曼彻斯特 EDI 爱丁堡 GLA 格拉斯哥 BHX 伯明翰 DUB 都柏林
        CDG 巴黎 ORY 巴黎奥利 NCE 尼斯 LYS 里昂 MRS 马赛 TLS 图卢兹 AMS 阿姆斯特丹 BRU 布鲁塞尔 LGG 列日 LUX 卢森堡
        FRA 法兰克福 MUC 慕尼黑 BER 柏林 DUS 杜塞尔多夫 HAM 汉堡 CGN 科隆 STR 斯图加特 HAJ 汉诺威 LEJ 莱比锡 ZRH 苏黎世 GVA 日内瓦 BSL 巴塞尔 VIE 维也纳 SZG 萨尔茨堡
        FCO 罗马 MXP 米兰 LIN 米兰 VCE 威尼斯 BLQ 博洛尼亚 NAP 那不勒斯 FLR 佛罗伦萨 PSA 比萨 MAD 马德里 BCN 巴塞罗那 AGP 马拉加 VLC 瓦伦西亚 ZAZ 萨拉戈萨 PMI 帕尔马 LIS 里斯本 OPO 波尔图
        CPH 哥本哈根 ARN 斯德哥尔摩 GOT 哥德堡 OSL 奥斯陆 BGO 卑尔根 HEL 赫尔辛基 RVN 罗瓦涅米 KEF 雷克雅未克 RIX 里加 VNO 维尔纽斯 TLL 塔林 MSQ 明斯克 KBP 基辅 IEV 基辅
        WAW 华沙 KRK 克拉科夫 PRG 布拉格 BUD 布达佩斯 OTP 布加勒斯特 SOF 索非亚 BEG 贝尔格莱德 ZAG 萨格勒布 LJU 卢布尔雅那 TIA 地拉那 SKP 斯科普里 ATH 雅典 MLA 马耳他 LCA 拉纳卡

        JFK 纽约 EWR 纽瓦克 LGA 纽约 LAX 洛杉矶 SFO 旧金山 ORD 芝加哥 IAD 华盛顿 DCA 华盛顿 BOS 波士顿 SEA 西雅图 LAS 拉斯维加斯 DFW 达拉斯 IAH 休斯敦 ATL 亚特兰大 MIA 迈阿密 DTW 底特律
        MSP 明尼阿波 PHL 费城 PDX 波特兰 SAN 圣迭戈 SJC 圣何塞 OAK 奥克兰 SMF 萨克拉门托 DEN 丹佛 PHX 菲尼克斯 SLC 盐湖城 MCO 奥兰多 TPA 坦帕 CLT 夏洛特 BWI 巴尔的摩 PIT 匹兹堡 CVG 辛辛那提
        MEM 孟菲斯 SDF 路易斯维尔 ANC 安克雷奇 FAI 费尔班克斯 HNL 檀香山 GUM 关岛 SPN 塞班 ROR 帕劳
        YVR 温哥华 YYZ 多伦多 YUL 蒙特利尔 YYC 卡尔加里 YEG 埃德蒙顿 YOW 渥太华 YHM 汉密尔顿
        MEX 墨西哥城 NLU 墨西哥城 CUN 坎昆 GDL 瓜达拉哈拉 TIJ 蒂华纳 HAV 哈瓦那 PTY 巴拿马城 BOG 波哥大 LIM 利马 SCL 圣地亚哥 EZE 布宜诺斯 GRU 圣保罗 GIG 里约 CCS 加拉加斯 UIO 基多

        SYD 悉尼 WSI 西悉尼 MEL 墨尔本 BNE 布里斯班 PER 珀斯 ADL 阿德莱德 CBR 堪培拉 OOL 黄金海岸 CNS 凯恩斯 DRW 达尔文 HBA 霍巴特 AKL 奥克兰 CHC 基督城 WLG 惠灵顿 ZQN 皇后镇
        NAN 楠迪 POM 莫尔兹比港 NOU 努美阿 PPT 帕皮提 HIR 霍尼亚拉
        """)

    static let airlines = table("""
        CA 中国国际航空 MU 中国东方航空 CZ 中国南方航空 HU 海南航空 ZH 深圳航空 SC 山东航空 3U 四川航空 MF 厦门航空 FM 上海航空 HO 吉祥航空 9C 春秋航空 KN 中国联合航空 JD 首都航空 GS 天津航空
        8L 祥鹏航空 PN 西部航空 TV 西藏航空 KY 昆明航空 EU 成都航空 GJ 长龙航空 G5 华夏航空 QW 青岛航空 CN 大新华航空 NS 河北航空 GX 北部湾航空 FU 福州航空 UQ 乌鲁木齐航空 Y8 金鹏航空
        OQ 重庆航空 DZ 东海航空 DR 瑞丽航空 RY 江西航空 AQ 九元航空 A6 湖南航空 GT 桂林航空 9H 长安航空 LT 龙江航空 GY 多彩贵州航空 JR 幸福航空 9D 天骄航空 O3 顺丰航空 I9 中州航空 GI 中原龙浩航空
        CX 国泰航空 HX 香港航空 UO 香港快运 HB 大湾区航空 NX 澳门航空 CI 中华航空 BR 长荣航空 JX 星宇航空 IT 台湾虎航 AE 华信航空 B7 立荣航空
        KE 大韩航空 OZ 韩亚航空 7C 济州航空 TW 德威航空 LJ 真航空 ZE 易斯达航空 BX 釜山航空 RS 首尔航空 YP 普莱米亚航空 JS 高丽航空
        JL 日本航空 NH 全日空 MM 乐桃航空 GK 捷星日本航空 IJ 春秋航空日本 7G 星悦航空 BC 天马航空
        OM 蒙古航空 MR 匈奴航空 SU 俄罗斯航空 S7 西伯利亚航空 U6 乌拉尔航空 HZ 极光航空 FV 俄罗斯国家航空 N4 北风航空 UT 优梯航空 KC 阿斯塔纳航空 DV 斯卡特航空 HY 乌兹别克斯坦航空 J2 阿塞拜疆航空
        SQ 新加坡航空 TR 酷航 MH 马来西亚航空 AK 亚洲航空 D7 亚航长途 OD 巴泽航空 FY 飞萤航空 BI 文莱皇家航空 TG 泰国国际航空 FD 泰国亚洲航空 XJ 泰国亚航长途 SL 泰国狮航 VZ 泰国越捷航空 PG 曼谷航空
        VN 越南航空 VJ 越捷航空 QH 越竹航空 BL 太平洋航空 VU 越旅航空 K6 柬埔寨国家航空 KR 柬埔寨航空 QD 景成国际航空 QV 老挝航空 8M 缅甸国际航空 UB 缅甸国家航空
        GA 印尼鹰航 QZ 印尼亚洲航空 JT 狮子航空 ID 巴泽航空 QG 连城航空 PR 菲律宾航空 5J 宿务太平洋航空 Z2 菲律宾亚洲航空 RW 菲律宾皇家航空
        AI 印度航空 6E 靛蓝航空 BG 孟加拉航空 BS 优速孟加拉航空 RA 尼泊尔航空 H9 喜马拉雅航空 B3 不丹航空 KB 不丹皇家航空 UL 斯里兰卡航空 PK 巴基斯坦航空 Q2 马尔代夫航空
        EK 阿联酋航空 EY 阿提哈德航空 QR 卡塔尔航空 G9 阿拉伯航空 FZ 迪拜航空 SV 沙特航空 GF 海湾航空 KU 科威特航空 WY 阿曼航空 W5 马汉航空 IR 伊朗航空 RJ 约旦皇家航空 LY 以色列航空 TK 土耳其航空 PC 飞马航空
        ET 埃塞俄比亚航空 MS 埃及航空 KQ 肯尼亚航空 SA 南非航空 MK 毛里求斯航空 AT 摩洛哥皇家航空 AH 阿尔及利亚航空 DT 安哥拉航空 TC 坦桑尼亚航空
        LH 汉莎航空 BA 英国航空 VS 维珍航空 AF 法国航空 KL 荷兰皇家航空 LX 瑞士国际航空 OS 奥地利航空 AZ 意大利航空 NO 尼奥斯航空 IB 西班牙航空 UX 欧罗巴航空 TP 葡萄牙航空 SK 北欧航空 AY 芬兰航空
        LO 波兰航空 OK 捷克航空 JU 塞尔维亚航空 SN 布鲁塞尔航空 CV 卢森堡货运航空 B2 白俄罗斯航空 A3 爱琴海航空 FI 冰岛航空 EI 爱尔兰航空
        UA 美国联合航空 AA 美国航空 DL 达美航空 HA 夏威夷航空 AS 阿拉斯加航空 AC 加拿大航空 WS 西捷航空 AM 墨西哥航空 LA 南美航空 FX 联邦快递 5X 联合包裹
        QF 澳洲航空 JQ 捷星航空 3K 捷星亚洲航空 VA 维珍澳洲航空 NZ 新西兰航空 FJ 斐济航空 PX 新几内亚航空
        """)

    private static func table(_ text: String) -> [String: String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return Dictionary(uniqueKeysWithValues: stride(from: 0, to: words.count - 1, by: 2).map { (words[$0], words[$0 + 1]) })
    }
}

extension Flight {
    /// Names from the tables above, by code. Whatever they lack keeps its own name.
    public var inChinese: Flight {
        var f = self
        f.city = Chinese.airports[place] ?? city
        f.airline = Chinese.airlines[String(number.prefix(2))] ?? airline
        if footnote.hasPrefix("VIA ") { f.footnote = "经停 " + footnote.dropFirst(4) }
        return f
    }
}
