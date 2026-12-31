import Foundation

/// Simplified Chinese names by IATA code, as mainland airports write them. A name is five characters
/// at most, the width of the column on the badge. firmware/tools/make_han.py draws every character
/// used here into the badge's font: after adding a new one, run it and flash the badge.
/// A badge with an older font gets the English name instead.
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
        HKD 函馆 KUH 钏路 AKJ 旭川 ISG 石垣 SHI 宫古 MMJ 松本
        UBN 乌兰巴托 ULN 乌兰巴托 VVO 海参崴 KHV 伯力 IKT 伊尔库茨克 UUS 南萨哈林斯克 YKS 雅库茨克 UUD 乌兰乌德 OVB 新西伯利亚 KJA 克拉斯诺 SVX 叶卡捷琳堡 KZN 喀山
        SVO 莫斯科 DME 莫斯科 VKO 莫斯科 LED 圣彼得堡
        ALA 阿拉木图 NQZ 阿斯塔纳 TSE 阿斯塔纳 CIT 奇姆肯特 GUW 阿特劳 SCO 阿克套 TAS 塔什干 SKD 撒马尔罕 BHK 布哈拉 FRU 比什凯克 BSZ 比什凯克 OSS 奥什 DYU 杜尚别 LBD 苦盏 ASB 阿什哈巴德
        GYD 巴库 TBS 第比利斯 EVN 埃里温
        SIN 新加坡 KUL 吉隆坡 SZB 梳邦 PEN 槟城 BKI 亚庇 TWU 斗湖 KCH 古晋 JHB 新山 LGK 兰卡威 MYY 美里 BWN 斯里巴加湾市
        BKK 曼谷 DMK 曼谷廊曼 HKT 普吉 CNX 清迈 CEI 清莱 USM 苏梅 KBV 甲米 HDY 合艾 UTP 芭堤雅 UTH 乌隆
        SGN 胡志明市 HAN 河内 DAD 岘港 CXR 芽庄 PQC 富国岛 HPH 海防 VCA 芹苴 DLI 大叻 HUI 顺化 VDH 洞海
        KTI 金边 PNH 金边 SAI 暹粒 REP 暹粒 KOS 西港 VTE 万象 LPQ 琅勃拉邦 PKZ 巴色 RGN 仰光 MDL 曼德勒 NYT 内比都
        CGK 雅加达 DPS 巴厘岛 SUB 泗水 KNO 棉兰 UPG 望加锡 YIA 日惹 MDC 美娜多 BTH 巴淡岛 LOP 龙目岛
        MNL 马尼拉 CEB 宿务 CRK 克拉克 KLO 长滩岛 MPH 长滩岛 DVO 达沃 PPS 公主港 TAG 薄荷岛 ILO 伊洛伊洛
        DEL 德里 BOM 孟买 BLR 班加罗尔 CCU 加尔各答 MAA 金奈 HYD 海得拉巴 COK 科钦 AMD 艾哈迈达巴德 GOI 果阿 GOX 果阿
        DAC 达卡 CGP 吉大港 KTM 加德满都 PKR 博卡拉 PBH 帕罗 CMB 科伦坡 HRI 汉班托塔 MLE 马累 ISB 伊斯兰堡 KHI 卡拉奇 LHE 拉合尔 KBL 喀布尔 HEA 赫拉特 STV 苏拉特

        DXB 迪拜 DWC 迪拜 AUH 阿布扎比 SHJ 沙迦 RKT 哈伊马角 DOH 多哈 KWI 科威特 BAH 巴林 MCT 马斯喀特 RUH 利雅得 JED 吉达 DMM 达曼 MED 麦地那 HAS 哈伊勒 TIF 塔伊夫 TUU 塔布克
        IKA 德黑兰 THR 德黑兰 BGW 巴格达 EBL 埃尔比勒 AMM 安曼 BEY 贝鲁特 TLV 特拉维夫 IST 伊斯坦布尔 SAW 伊斯坦布尔 ESB 安卡拉 AYT 安塔利亚 ADB 伊兹密尔
        CAI 开罗 SPX 开罗 HBE 亚历山大 SSH 沙姆沙伊赫 HRG 赫尔格达 ADD 亚的斯亚贝巴 NBO 内罗毕 DAR 达累斯萨拉姆 ZNZ 桑给巴尔 EBB 恩德培 KGL 基加利 JIB 吉布提 KRT 喀土穆
        JNB 约翰内斯堡 CPT 开普敦 DUR 德班 HRE 哈拉雷 LUN 卢萨卡 MPM 马普托 LAD 卢安达 NBJ 卢安达 WDH 温得和克 GBE 哈博罗内 TNR 塔那那利佛 MRU 毛里求斯 SEZ 塞舌尔 RUN 留尼汪
        LOS 拉各斯 ABV 阿布贾 ACC 阿克拉 ABJ 阿比让 DSS 达喀尔 CMN 卡萨布兰卡 RAK 马拉喀什 ALG 阿尔及尔 TUN 突尼斯 FIH 金沙萨 DLA 杜阿拉

        LHR 伦敦 LGW 伦敦 STN 伦敦 LTN 伦敦 LCY 伦敦 MAN 曼彻斯特 EDI 爱丁堡 GLA 格拉斯哥 BHX 伯明翰 DUB 都柏林
        CDG 巴黎 ORY 巴黎奥利 NCE 尼斯 LYS 里昂 MRS 马赛 TLS 图卢兹 AMS 阿姆斯特丹 BRU 布鲁塞尔 LGG 列日 LUX 卢森堡
        FRA 法兰克福 MUC 慕尼黑 BER 柏林 DUS 杜塞尔多夫 HAM 汉堡 CGN 科隆 STR 斯图加特 HAJ 汉诺威 LEJ 莱比锡 ZRH 苏黎世 GVA 日内瓦 BSL 巴塞尔 VIE 维也纳 SZG 萨尔茨堡
        FCO 罗马 MXP 米兰 LIN 米兰 VCE 威尼斯 BLQ 博洛尼亚 NAP 那不勒斯 FLR 佛罗伦萨 PSA 比萨 MAD 马德里 BCN 巴塞罗那 AGP 马拉加 VLC 瓦伦西亚 ZAZ 萨拉戈萨 PMI 帕尔马 LIS 里斯本 OPO 波尔图
        CPH 哥本哈根 ARN 斯德哥尔摩 GOT 哥德堡 OSL 奥斯陆 BGO 卑尔根 HEL 赫尔辛基 RVN 罗瓦涅米 KEF 雷克雅未克 RIX 里加 VNO 维尔纽斯 TLL 塔林 MSQ 明斯克 KBP 基辅 IEV 基辅
        WAW 华沙 KRK 克拉科夫 PRG 布拉格 BUD 布达佩斯 OTP 布加勒斯特 SOF 索非亚 BEG 贝尔格莱德 ZAG 萨格勒布 LJU 卢布尔雅那 TIA 地拉那 SKP 斯科普里 ATH 雅典 MLA 马耳他 LCA 拉纳卡

        JFK 纽约 EWR 纽瓦克 LGA 纽约 LAX 洛杉矶 ONT 安大略 SFO 旧金山 ORD 芝加哥 IAD 华盛顿 DCA 华盛顿 BOS 波士顿 SEA 西雅图 LAS 拉斯维加斯 DFW 达拉斯 IAH 休斯敦 ATL 亚特兰大 MIA 迈阿密 DTW 底特律
        MSP 明尼阿波利斯 PHL 费城 PDX 波特兰 SAN 圣迭戈 SJC 圣何塞 OAK 奥克兰 SMF 萨克拉门托 DEN 丹佛 PHX 菲尼克斯 SLC 盐湖城 MCO 奥兰多 TPA 坦帕 CLT 夏洛特 BWI 巴尔的摩 PIT 匹兹堡 CVG 辛辛那提
        MEM 孟菲斯 SDF 路易斯维尔 ANC 安克雷奇 FAI 费尔班克斯 HNL 檀香山 GUM 关岛 SPN 塞班 ROR 帕劳
        YVR 温哥华 YYZ 多伦多 YUL 蒙特利尔 YYC 卡尔加里 YEG 埃德蒙顿 YOW 渥太华 YHM 汉密尔顿 YKF 基奇纳 YYB 北湾 YBR 布兰登 YQU 大草原城 YPY 奇佩维安堡 YPX 普维尔尼图克 YGW 库居阿尔阿皮克 YZV 七岛市 YHY 干草河 YSM 史密斯堡
        YUY 鲁安诺兰达 YBG 萨格奈 YVO 瓦勒多 YGR 马德莱娜群岛 YVP 库朱瓦克 YMT 希布加莫 YND 加蒂诺 YWK 瓦布什 ZBF 巴瑟斯特 YQX 甘德 FSP 圣皮埃尔 RIH 里奥阿托
        MEX 墨西哥城 NLU 墨西哥城 CUN 坎昆 GDL 瓜达拉哈拉 TIJ 蒂华纳 HAV 哈瓦那 PTY 巴拿马城 BOG 波哥大 LIM 利马 SCL 圣地亚哥 EZE 布宜诺斯艾利斯 GRU 圣保罗 GIG 里约热内卢 CCS 加拉加斯 UIO 基多

        SYD 悉尼 WSI 西悉尼 MEL 墨尔本 BNE 布里斯班 PER 珀斯 ADL 阿德莱德 CBR 堪培拉 OOL 黄金海岸 CNS 凯恩斯 DRW 达尔文 HBA 霍巴特 AKL 奥克兰 CHC 基督城 WLG 惠灵顿 ZQN 皇后镇
        NAN 楠迪 POM 莫尔兹比港 NOU 努美阿 PPT 帕皮提 HIR 霍尼亚拉

        FLL 劳德代尔堡 AUS 奥斯汀 BNA 纳什维尔 RDU 罗利 STL 圣路易斯 MCI 堪萨斯城 CLE 克利夫兰 MSY 新奥尔良 IND 印第安纳波利斯 CMH 哥伦布 SNA 圣安娜 SAT 圣安东尼奥 RSW 迈尔斯堡 DAL 达拉斯 OKC 俄克拉何马 JAX 杰克逊维尔
        MKE 密尔沃基 TUS 图森 OMA 奥马哈 BOI 博伊西 RNO 里诺 ASE 阿斯彭 ABQ 阿尔伯克基 GEG 斯波坎 MDW 芝加哥 CHS 查尔斯顿 RIC 里士满 HOU 休斯敦 TUL 塔尔萨 PSP 棕榈泉 GRR 大急流城 BZN 博兹曼 BHM 伯明翰 BDL 哈特福德
        DSM 得梅因 BUR 伯班克 COS 科罗拉多泉 BUF 布法罗 XNA 费耶特维尔 ELP 埃尔帕索 ORF 诺福克 TYS 诺克斯维尔 DJT 西棕榈滩 PBI 西棕榈滩 LIT 小石城 OGG 毛伊岛 SAV 萨凡纳 SRQ 萨拉索塔 PNS 彭萨科拉 MSN 麦迪逊 ICT 威奇托
        EGE 伊格尔 GSP 格林维尔 SGF 斯普林菲尔德 HSV 亨茨维尔 FAT 弗雷斯诺 SYR 锡拉丘兹 CID 锡达拉皮兹 LEX 列克星敦 DAY 代顿 GSO 格林斯伯勒 PVD 普罗维登斯 SBN 南本德 ALB 奥尔巴尼 CHA 查塔努加 KOA 科纳 AVL 阿什维尔 RAP 拉皮德城
        EYW 基韦斯特 ROC 罗切斯特 FSD 苏福尔斯 RDM 雷德蒙德 EUG 尤金 HPN 怀特普莱恩斯 FAR 法戈 DRO 杜兰戈 MAF 米德兰 VPS 瓦尔帕莱索 LBB 拉伯克 SAF 圣菲 ECP 巴拿马市海滩 SBA 圣巴巴拉 TLH 塔拉哈西 HDN 海登 MLI 莫林 FWA 韦恩堡
        ATW 阿普尔顿 LNK 林肯 GJT 大章克申 LGB 长滩 MTJ 蒙特罗斯 JAN 杰克逊 SHV 什里夫波特 SUN 太阳谷 JAC 杰克逊霍尔 PSC 帕斯科 TVC 特拉弗斯城 GRB 格林贝 AMA 阿马里洛 LIH 利胡埃 BIL 比灵斯 PIA 皮奥里亚 CPR 卡斯珀 MFR 梅德福
        MRY 蒙特雷 BTR 巴吞鲁日 MDT 哈里斯堡 MFE 麦卡伦 IDA 爱达荷瀑布 FCA 卡利斯佩尔 MSO 米苏拉 CHO 夏洛茨维尔 MYR 默特尔比奇 MOB 莫比尔 BIS 俾斯麦 STS 圣罗莎 CAE 哥伦比亚 AGS 奥古斯塔 ROA 罗阿诺克 LFT 拉斐特 GNV 盖恩斯维尔
        GPT 格尔夫波特 ILM 威尔明顿 TRI 布里斯托尔 GUC 甘尼森 ABI 阿比林 SBP 奥比斯波 EVV 埃文斯维尔 MGM 蒙哥马利 ABE 阿伦敦 CRP 科珀斯克里斯蒂 BLI 贝灵厄姆 SGU 圣乔治 GRK 基林 BMI 布卢明顿 BTV 伯灵顿 COU 哥伦比亚 CAK 阿克伦
        AEX 亚历山大 MLU 门罗 MHK 曼哈顿 DAB 代托纳 XWA 威利斯顿 PAE 埃弗里特 CMI 尚佩恩 LRD 拉雷多 SCF 斯科茨代尔 FNT 弗林特 ROW 罗斯韦尔 MLB 墨尔本 BFL 贝克斯菲尔德 HRL 哈灵根 VNY 范奈斯 SCE 州学院 HVN 纽黑文 ACV 阿克塔
        BRO 布朗斯维尔 AVP 斯克兰顿 ISP 艾斯利普 JNU 朱诺 KTN 凯奇坎 SIT 锡特卡 GTR 哥伦布 HLN 海伦娜 LAW 劳顿 GCC 吉列 GTF 大瀑布城 CLL 大学城 CWA 莫西尼 RDD 雷丁 ACT 韦科 LSE 拉克罗斯 FAY 费耶特维尔 LBF 北普拉特 SJT 圣安吉洛
        PUW 普尔曼 CEZ 科尔特斯 LCH 查尔斯湖 MOT 迈诺特 ALO 滑铁卢 AIA 阿莱恩斯 PUB 普韦布洛 EAR 卡尼 PRC 普雷斯科特 FOD 道奇堡 FSM 史密斯堡 TYR 泰勒 DIK 迪金森 MCK 麦库克 LNS 兰开斯特 VLD 瓦尔多斯塔 ALS 阿拉莫萨 CLD 卡尔斯巴德
        PIR 皮尔 RIW 里弗顿 YKM 亚基马 TXK 特克萨卡纳 DLH 德卢斯 MBS 萨吉诺 EAT 韦纳奇 BQK 不伦瑞克 DHN 多森 HYS 海斯 LAR 拉勒米 BFF 斯科茨布拉夫 SLN 萨利纳 HOT 温泉城 SPS 威奇托瀑布 SWO 斯蒂尔沃特 GRI 格兰德岛 SCK 斯托克顿 LAN 兰辛
        EAU 欧克莱尔 ALW 沃拉沃拉 CYS 夏延 COD 科迪 DDC 道奇城 RKS 岩泉 SHR 谢里登 JLN 乔普林 BPT 博蒙特 CMX 汉考克 MCW 梅森城 MKG 马斯基根 GLH 格林维尔 MKL 杰克逊 DEC 迪凯特 DVL 魔鬼湖 LBL 利伯勒尔 BIH 毕晓普 CVN 克洛维斯 SUX 苏城
        HRO 哈里森 ITH 伊萨卡 PWM 波特兰 AZO 卡拉马祖 MQT 马凯特 GGG 朗维尤 ERI 伊利 CDR 沙德伦 JMS 詹姆斯敦 AFW 沃思堡 GCK 加登城 LAF 拉斐特 JST 约翰斯敦 MWA 马里恩 TEX 特柳赖德 MHT 曼彻斯特 UIN 昆西 LYH 林奇堡 YUM 尤马 MGW 摩根敦
        PAH 帕迪尤卡 BTM 比尤特 FMN 法明顿 HOB 霍布斯 ATY 沃特敦 FLG 弗拉格斯塔夫 BGR 班戈 ACY 大西洋城 ILG 威尔明顿 ORH 伍斯特 LWS 刘易斯顿 CNY 摩押 SLK 萨拉纳克湖 IWD 艾恩伍德 SHD 斯汤顿 MVY 玛莎葡萄园 ITO 希洛 RFD 罗克福德 CKB 克拉克斯堡
        OWB 欧文斯伯勒 LAL 莱克兰 TAD 特立尼达 TTN 特伦顿 RWL 罗林斯 HYA 海恩尼斯 CRW 查尔斯顿 SWF 纽堡 PGD 蓬塔戈尔达 LWB 刘易斯堡 ELY 伊利 SMX 圣玛丽亚 SBY 索尔兹伯里 AZA 菲尼克斯 TWF 特温福尔斯 EWN 新伯尔尼 PSM 朴次茅斯 SPI 斯普林菲尔德
        HUF 特雷霍特 JQF 康科德 PVU 普罗沃 SFB 奥兰多

        YLW 基洛纳 YWG 温尼伯 YYJ 维多利亚 YHZ 哈利法克斯 YQB 魁北克 YXE 萨斯卡通 YXS 乔治王子城 YQR 里贾纳 ZNA 纳奈莫 YCD 纳奈莫 YQQ 科莫克斯 YXT 特雷斯 YYT 圣约翰斯 YKA 坎卢普斯 YXY 怀特霍斯 YHU 蒙特利尔 YQT 桑德贝 YXJ 圣约翰堡
        YSB 萨德伯里 YXU 伦敦 YTS 蒂明斯 YPW 鲍威尔河 YZF 黄刀镇 YYF 彭蒂克顿 YQM 蒙克顿 YGG 甘吉斯 YWH 维多利亚 YYG 夏洛特敦 YFC 弗雷德里克顿 YAM 苏圣玛丽 YQG 温莎 YWL 威廉姆斯湖 YSJ 圣约翰 YTZ 多伦多 YXC 克兰布鲁克 YBL 坎贝尔河
        YYD 史密瑟斯 YPR 鲁珀特港 YDF 鹿湖 QBC 贝拉库拉 YZP 桑兹皮特 YXX 阿伯茨福德 YQY 悉尼 YZT 哈迪港 YQZ 克内尔 ZEL 贝拉贝拉 YCG 卡斯尔加 YZZ 特雷尔 ZMT 马塞特 YAZ 托菲诺 YMM 麦克默里堡

        SJD 洛斯卡沃斯 PVR 巴亚尔塔港 MTY 蒙特雷 QRO 克雷塔罗 BJX 莱昂 CZM 科苏梅尔 MLM 莫雷利亚 TQO 图卢姆 MID 梅里达 CUU 奇瓦瓦 SLP 圣路易斯波托西 MZT 马萨特兰 AGU 阿瓜斯卡连特斯 OAX 瓦哈卡 ZIH 锡瓦塔内霍 HUX 瓦图尔科 TRC 托雷翁 ZCL 萨卡特卡斯
        LTO 洛雷托 ZLO 曼萨尼约 VER 韦拉克鲁斯 LAP 拉巴斯 PBC 普埃布拉 TAM 坦皮科 PXM 埃斯孔迪多港 TPQ 特皮克 ACA 阿卡普尔科 NAS 拿骚 GGT 埃克苏马 MHH 马什港 ELH 北伊柳塞拉 FPO 弗里波特 GHB 总督港 BIM 比米尼 ZSA 圣萨尔瓦多
        PUJ 蓬塔卡纳 SDQ 圣多明各 STI 圣地亚哥 POP 普拉塔港 LRM 拉罗马纳 AZS 萨马纳 SJU 圣胡安 BQN 阿瓜迪亚 PSE 庞塞 MBJ 蒙特哥贝 KIN 金斯敦 OCJ 奥乔里奥斯 SNU 圣克拉拉 HOG 奥尔金 CMW 卡马圭 SCU 圣地亚哥 VRA 巴拉德罗 CAP 海地角
        STT 圣托马斯 STX 圣克罗伊 GCM 大开曼岛 CYB 开曼布拉克 POS 西班牙港 TAB 多巴哥 CUR 库拉索 AUA 阿鲁巴 BON 博奈尔 SXM 圣马丁 PLS 普罗维登西 UVF 圣卢西亚 BGI 布里奇敦 ANU 安提瓜 GND 格林纳达 BDA 百慕大 SKB 圣基茨 FDF 法兰西堡
        PTP 瓜德罗普 SVD 圣文森特 EIS 托尔托拉 AXA 安圭拉 DOM 多米尼克 CAY 卡宴 PBM 帕拉马里博 GEO 乔治敦 SAP 圣佩德罗 XPL 科马亚瓜 RTB 罗阿坦 GUA 危地马拉城 BZE 伯利兹城 SAL 圣萨尔瓦多 SJO 圣何塞 LIR 利韦里亚 MGA 马那瓜
        MDE 麦德林 CTG 卡塔赫纳 CLO 卡利 BAQ 巴兰基亚 PEI 佩雷拉 GYE 瓜亚基尔 MAR 马拉开波 VVI 圣克鲁斯 CBB 科恰班巴 MVD 蒙得维的亚 ASU 亚松森 COR 科尔多瓦 VCP 坎皮纳斯 FOR 福塔莱萨 REC 累西腓 BSB 巴西利亚 SSA 萨尔瓦多 CNF 贝洛奥里藏特
        MAO 马瑙斯 BEL 贝伦

        LPA 大加那利岛 SVQ 塞维利亚 BIO 毕尔巴鄂 TFS 特内里费 TFN 特内里费 ALC 阿利坎特 ACE 兰萨罗特岛 FUE 富埃特文图拉岛 IBZ 伊维萨岛 LCG 拉科鲁尼亚 VGO 维戈 OVD 奥维耶多 XRY 赫雷斯 LEI 阿尔梅里亚 GRX 格拉纳达 SCQ 圣地亚哥 MAH 梅诺卡岛
        SDR 桑坦德 MLN 梅利利亚 PNA 潘普洛纳 EAS 圣塞瓦斯蒂安 SPC 拉帕尔马 BJZ 巴达霍斯 RMU 穆尔西亚 ODB 科尔多瓦 CDT 卡斯特利翁 GRO 赫罗纳 LEU 拉塞乌杜尔赫利 RJL 洛格罗尼奥 FAO 法鲁 FNC 丰沙尔 PDL 蓬塔德尔加达 TER 特塞拉
        NCL 纽卡斯尔 ABZ 阿伯丁 BFS 贝尔法斯特 BHD 贝尔法斯特 BRS 布里斯托尔 INV 因弗内斯 LBA 利兹 HUY 亨伯赛德 NWI 诺里奇 LPL 利物浦 LDY 伦敦德里 SOU 南安普敦 MME 蒂赛德 SEN 绍森德 CWL 加的夫 EXT 埃克塞特 NQY 纽基 PIK 格拉斯哥 GCI 根西岛
        JER 泽西岛 IOM 马恩岛 GIB 直布罗陀 ORK 科克 SNN 香农 NOC 诺克 KIR 凯里
        BOD 波尔多 NTE 南特 MPL 蒙彼利埃 PUF 波城 BIQ 比亚里茨 RNS 雷恩 GNB 格勒诺布尔 BES 布雷斯特 SXB 斯特拉斯堡 CMF 尚贝里 CFE 克莱蒙费朗 BVA 巴黎博韦 LIG 利摩日 CCF 卡尔卡松 CRL 沙勒罗瓦 MST 马斯特里赫特 EIN 埃因霍温 RTM 鹿特丹
        NUE 纽伦堡 BRE 不来梅 DRS 德累斯顿 FDH 腓特烈港 FMM 梅明根 INN 因斯布鲁克 GRZ 格拉茨 LNZ 林茨 TRN 都灵 BGY 贝加莫 VRN 维罗纳 CTA 卡塔尼亚 BRI 巴里 PMO 巴勒莫 CIA 罗马 GOA 热那亚 BZO 博尔扎诺 OLB 奥尔比亚 SUF 拉默齐亚
        AOI 安科纳 CAG 卡利亚里 SKG 塞萨洛尼基 HER 伊拉克利翁 CFU 科孚岛 ECN 尼科西亚 PFO 帕福斯 SPU 斯普利特 DBV 杜布罗夫尼克 SJJ 萨拉热窝 TGD 波德戈里察 PRN 普里什蒂纳 INI 尼什 KVO 克拉列沃 VAR 瓦尔纳 PDV 普罗夫迪夫 BOJ 布尔加斯
        CLJ 克卢日 TSR 蒂米什瓦拉 GHV 布拉索夫 CND 康斯坦察 CRA 克拉约瓦 IAS 雅西 SBZ 锡比乌 DEB 德布勒森 BTS 布拉迪斯拉发 RMO 基希讷乌 GDN 格但斯克 POZ 波兹南 WRO 弗罗茨瓦夫 WMI 华沙 KTW 卡托维兹 RZE 热舒夫 PLQ 帕兰加
        BLL 比隆 AAL 奥尔堡 LPI 林雪平 SCR 塞伦 TOS 特罗姆瑟 SVG 斯塔万格 TRD 特隆赫姆 KRS 克里斯蒂安桑 AES 奥勒松 TRF 桑讷菲尤尔 ALF 阿尔塔 EVE 哈尔斯塔 HAU 海于格松 KKN 希尔克内斯 LYR 朗伊尔城 MOL 莫尔德 RRS 勒罗斯 SOG 松达尔 FDE 弗勒 HOV 厄什塔 OLA 奥兰 SDN 桑纳讷 SRP 斯图尔 SZZ 什切青 KTT 基蒂莱 KAO 库萨莫 IVL 伊瓦洛 ENF 埃农泰基厄 AEY 阿克雷里
        MRV 矿水城 KRR 克拉斯诺达尔 MCX 马哈奇卡拉 AER 索契 KUF 萨马拉 UFA 乌法 TJM 秋明 VOG 伏尔加格勒 CEK 车里雅宾斯克 GRV 格罗兹尼 PEE 彼尔姆 OGZ 弗拉季高加索 BUS 巴统 KUT 库塔伊西 URA 乌拉尔斯克 UGC 乌尔根奇

        COV 阿达纳 ADA 阿达纳 ASR 开塞利 GZT 加济安泰普 TZX 特拉布宗 BAL 巴特曼 NAV 内夫谢希尔 SZF 萨姆松 DIY 迪亚巴克尔 VAN 凡城 BJV 博德鲁姆 RZV 里泽 KYA 科尼亚 DLM 达拉曼 ERZ 埃尔祖鲁姆 OGU 奥尔杜 EZS 埃拉泽 HTY 哈塔伊
        GNY 尚勒乌尔法 MLX 马拉蒂亚 MQM 马尔丁 KCM 卡赫拉曼马拉什 DNZ 代尼兹利 KSY 卡尔斯 GZP 加济帕夏 VAS 锡瓦斯 NKT 舍尔纳克 IGD 厄德尔 MSR 穆什 ERC 埃尔津詹 ADF 阿德亚曼 NOP 锡诺普 TJK 托卡特 MZH 阿马西亚 EDO 埃德雷米特 ISE 伊斯帕尔塔
        KFS 卡斯塔莫努 KZR 屈塔希亚 SXZ 锡尔特 ONQ 宗古尔达克 TBZ 大不里士 SYZ 设拉子 MHD 马什哈德 IFN 伊斯法罕 GBT 戈尔甘 OMH 乌尔米耶 BSR 巴士拉 ISU 苏莱曼尼亚 KIK 基尔库克 NJF 纳杰夫 DAM 大马士革 ALP 阿勒颇 ETM 埃拉特 SLL 塞拉莱
        ULH 欧拉 RSI 红海

        TRZ 蒂鲁吉 TRV 特里凡得琅 CCJ 卡利卡特 ATQ 阿姆利则 IXE 芒格洛尔 PNQ 浦那 JAI 斋浦尔 LKO 勒克瑙 GAU 古瓦哈提 CNN 坎努尔 CJB 哥印拜陀 IXC 昌迪加尔 VTZ 维沙卡帕特南 BBI 布巴内什瓦尔 IXB 巴格多格拉 VNS 瓦拉纳西 NMI 新孟买 MUX 木尔坦
        SKT 锡亚尔科特 PEW 白沙瓦 LYP 费萨拉巴德 UET 奎达 PHH 博卡拉 BWA 拜拉瓦 ZYL 锡尔赫特 KHT 霍斯特

        KBR 哥打巴鲁 SBW 诗巫 BTU 民都鲁 TGG 瓜拉登嘉楼 AOR 亚罗士打 SDK 山打根 LBU 纳闽 IPH 怡保 KUA 关丹 MKZ 马六甲 PKU 北干巴鲁 PDG 巴东 BTJ 班达亚齐 PLM 巨港 SRG 三宝垄 PNK 坤甸 BPN 巴厘巴板 TKG 楠榜 LBJ 拉布安巴焦
        BDJ 马辰 TJQ 勿里洞 PLW 帕卢 KJT 万隆 BDO 万隆 KKC 孔敬 UBP 乌汶 URT 素叻他尼 NST 洛坤 UIH 归仁 DIL 帝力

        MMY 宫古岛 UBJ 山口宇部 OBO 带广 TSJ 对马 MMB 女满别 SYO 庄内 ASJ 奄美 MSJ 三泽 FUJ 五岛福江 NKM 名古屋小牧 ONJ 大馆能代 SHM 南纪白滨 HAC 八丈岛 IWJ 萩石见 NTQ 能登 GAJ 山形 SHB 中标津 OKE 冲永良部 MBE 纹别 WKJ 稚内 KUM 屋久岛 IWK 岩国
        UEO 久米岛 OGN 与那国 MMD 南大东 KTD 北大东 KKX 喜界岛 TKN 德之岛 RNJ 与论 TNE 种子岛 RIS 利尻 OIR 奥尻 IKI 壱岐 TJH 但马 OIM 大岛 AXJ 天草

        MCY 阳光海岸 LST 朗塞斯顿 BNK 巴利纳 CFS 科夫斯港 NTL 纽卡斯尔 MQL 米尔迪拉 WGA 沃加沃加 DBO 达博 PQQ 麦夸里港 ABX 奥尔伯里 HTI 汉密尔顿岛 TSV 汤斯维尔 DPO 德文波特 BWT 伯尼 MIM 梅林布拉 TMW 塔姆沃思 OAG 奥兰治 GFF 格里菲斯
        ARM 阿米代尔 PPP 圣灵群岛 AYQ 艾尔斯岩 HVB 赫维湾 LDH 豪勋爵岛 MYA 莫鲁亚 BHQ 布罗肯希尔 OOM 库马 MRZ 莫里 NRA 纳兰德拉 ASP 爱丽斯泉 WTB 图文巴 PKE 帕克斯 AVV 阿瓦隆 RAR 拉罗汤加 HLZ 哈密尔顿 VLI 维拉港 NLK 诺福克岛 TBU 努库阿洛法

        ORN 奥兰 CZL 君士坦丁 AAE 安纳巴 BJA 贝贾亚 BSK 比斯克拉 ELU 瓦德 QSF 塞提夫 TLM 特莱姆森 HME 哈西迈萨乌德 RBA 拉巴特 AGA 阿加迪尔 TNG 丹吉尔 TTU 得土安 NDR 纳祖尔 FEZ 非斯 VIL 达赫拉 NBE 恩菲达 MIR 莫纳斯提尔 DJE 杰尔巴
        MJI 的黎波里 BEN 班加西 MRA 米苏拉塔 ALY 亚历山大 LXR 卢克索 RMF 马萨阿拉姆 ASW 阿斯旺 SID 萨尔岛 BVC 博阿维斯塔 VXE 圣维森特 HGA 哈尔格萨 MGQ 摩加迪沙 BSA 博萨索 BZV 布拉柴维尔 PNR 黑角 LBV 利伯维尔 CKY 科纳克里 COO 科托努
        DZA 马约特 LFW 洛美 NSI 雅温得 NKC 努瓦克肖特 SSG 马拉博 NIM 尼亚美 BKO 巴马科 PZU 苏丹港 ASM 阿斯马拉 MBA 蒙巴萨 JRO 乞力马扎罗 OUA 瓦加杜古 NDJ 恩贾梅纳 BJL 班珠尔

        TIV 蒂瓦特 AJI 阿勒 LUK 辛辛那提

        KLU 克拉根福 MHQ 玛丽港 BNX 巴尼亚卢卡 OMO 莫斯塔尔 TZL 图兹拉 ACH 圣加仑 BRQ 布尔诺 KSC 科希策 RDO 拉多姆
        DTM 多特蒙德 FMO 明斯特 GWT 叙尔特 HDF 黑灵斯多夫 HHN 哈恩 NRN 韦策
        AAR 奥胡斯 KRP 卡鲁普 RNN 博恩霍尔姆 SGD 森讷堡 FAE 法罗群岛 GOH 努克 JAV 伊卢利萨特 SFJ 康克鲁斯瓦格
        TAY 塔尔图 URE 库雷萨雷 KUN 考纳斯 BOO 博德 KRN 基律纳 LLA 吕勒奥 OSD 厄斯特松德 UME 于默奥 VBY 维斯比
        JOE 约恩苏 JYV 于韦斯屈莱 KAJ 卡亚尼 KEM 凯米 KOK 科科拉 KUO 库奥皮奥 OUL 奥卢 TKU 图尔库 TMP 坦佩雷 VAA 瓦萨
        LEN 莱昂 VIT 维多利亚 VLL 瓦拉多利德 AJA 阿雅克肖 BIA 巴斯蒂亚 CLY 卡尔维 FSC 菲加里 LDE 卢尔德 LIL 里尔 BOH 伯恩茅斯 EMA 东米德兰兹
        AHO 阿尔盖罗 BDS 布林迪西 CIY 科米索 CRV 克罗托内 EBA 厄尔巴岛 LMP 兰佩杜萨 PEG 佩鲁贾 PNL 潘泰莱里亚 PSR 佩斯卡拉 QSR 萨莱诺 REG 雷焦 RMI 里米尼 TPS 特拉帕尼 TRS 的里雅斯特 TSF 特雷维索
        AOK 卡尔帕索斯 CHQ 哈尼亚 EFL 凯法利尼亚 GPA 帕特雷 JMK 米科诺斯 JSI 斯基亚索斯 JTR 圣托里尼 KGS 科斯岛 KLX 卡拉马塔 KVA 卡瓦拉 LXS 利姆诺斯 MJT 米蒂利尼 PVK 普雷韦扎 RHO 罗得岛 SMI 萨摩斯 ZTH 扎金索斯
        OSI 奥西耶克 PUY 普拉 RJK 里耶卡 ZAD 扎达尔 OHD 奥赫里德 BCM 巴克乌 OMR 奥拉迪亚 SCV 苏恰瓦 TGM 穆列什
        DBB 阿拉曼 HMB 索哈杰 MUH 马特鲁港 ADJ 安曼马尔卡 AQJ 亚喀巴 ELQ 盖西姆 ESU 索维拉 OUD 乌季达 OZZ 瓦尔扎扎特 NOS 诺西贝 GAY 伽耶 IDR 印多尔 IXM 马杜赖
        BFV 武里南 CJM 春蓬 HHQ 华欣 KOP 那空帕农 LOE 黎府 LPT 南邦 MAQ 湄索 NAW 那拉提瓦 NNT 难府 PHS 彭世洛 ROI 黎逸 SNO 沙功那空 TST 董里 UNN 拉廊
        BMV 邦美蜀 CAH 金瓯 DIN 奠边府 PXU 波来古 TBB 绥和 THD 清化 VCL 朱莱 VCS 昆岛 VDO 云屯 VII 荣市 VKG 迪石
        BCD 巴科洛德 BXU 武端 CBO 哥打巴托 CGY 卡加延德奥罗 CYZ 考阿延 DGT 杜马格特 DPL 第波罗 DRP 黎牙实比 GES 桑托斯将军城 LAO 拉瓦格 OZC 奥萨米斯 PAG 帕加迪安 RXS 罗哈斯 TAC 塔克洛班 TUG 土格加劳 VRC 维拉克 ZAM 三宝颜
        AAP 三马林达 AMQ 安汶 BEJ 贝劳 BKS 明古鲁 BMU 比马 BUU 穆阿拉邦戈 BWX 外南梦 DHX 谏义里 DJB 占碑 DJJ 查亚普拉 DTB 锡朗伊特 GTO 哥伦打洛 HLP 哈利姆 KDI 肯达里 KOE 古邦 LLJ 卢布林高 MLG 玛琅
        PGK 槟港 PKN 庞卡兰布翁 PKY 帕朗卡拉亚 SKJ 山口洋 SMQ 桑皮特 SOC 梭罗 SOQ 索龙 SWQ 松巴哇 TIM 蒂米卡 TMC 坦博拉卡 TNJ 丹戎槟榔 TRK 打拉根 TTE 特尔纳特 WGP 瓦英阿普 WNI 旺吉旺吉
        ALH 奥尔巴尼 BCI 巴卡尔丁 BDB 班达伯格 BKQ 布莱科尔 BME 布鲁姆 CTL 查尔维尔 CVQ 卡那封 EMD 埃默拉尔德 EPR 埃斯佩兰斯 GET 杰拉尔顿 GLT 格拉德斯通 ISA 芒特艾萨 IVR 因弗雷尔 KGI 卡尔古利 KNX 库努纳拉 KTA 卡拉萨
        LEA 利尔蒙斯 LRE 朗里奇 LVO 拉弗顿 MJK 蒙基米亚 MKY 麦凯 MMG 马格尼特山 MOV 莫兰巴 ONS 昂斯洛 PBO 帕拉伯杜 PHE 黑德兰港 RMA 昆州罗马 ROK 罗克汉普顿 WEI 韦帕 WUN 威卢纳 ZBL 比洛伊拉 ZNE 纽曼 CCK 科科斯群岛 XCH 圣诞岛
        BHE 布莱尼姆 CHT 查塔姆群岛 DUD 达尼丁 GIS 吉斯伯恩 IVC 因弗卡吉尔 KKE 凯里凯里 NPE 内皮尔 NPL 新普利茅斯 NSN 纳尔逊 PMR 北帕默斯顿 ROT 罗托鲁阿 TRG 陶朗阿 TUO 陶波 WAG 旺阿努伊 WHK 法卡塔尼 WRE 旺阿雷
        APW 阿皮亚 INU 瑙鲁 IUE 纽埃 MUA 蒙达 SON 桑托
        ACK 楠塔基特 AUG 奥古斯塔 BHB 巴港 HEZ 纳奇兹 HHH 希尔顿黑德 LEB 莱巴嫩 MEI 默里迪恩 MSS 马塞纳 OTH 北本德 PIB 劳雷尔 PIE 克利尔沃特 PQI 普雷斯克艾尔 PVC 普罗温斯敦 RKD 罗克兰 RUT 拉特兰 SBD 圣贝纳迪诺 VCT 维多利亚 VRB 维罗海滩
        TGZ 图斯特拉 XSC 南凯科斯 LER 伦斯特 GBZ 大屏障岛
        """)

    static let airlines = table("""
        CA 中国国际航空 MU 中国东方航空 CZ 中国南方航空 HU 海南航空 ZH 深圳航空 SC 山东航空 3U 四川航空 MF 厦门航空 FM 上海航空 HO 吉祥航空 9C 春秋航空 KN 中国联合航空 JD 首都航空 GS 天津航空
        8L 祥鹏航空 PN 西部航空 TV 西藏航空 KY 昆明航空 EU 成都航空 GJ 长龙航空 G5 华夏航空 QW 青岛航空 CN 大新华航空 NS 河北航空 GX 北部湾航空 FU 福州航空 UQ 乌鲁木齐航空 Y8 金鹏航空
        OQ 重庆航空 DZ 东海航空 DR 瑞丽航空 RY 江西航空 AQ 九元航空 A6 湖南航空 GT 桂林航空 9H 长安航空 LT 龙江航空 GY 多彩贵州航空 JR 幸福航空 9D 天骄航空 O3 顺丰航空 I9 中州航空 GI 中原龙浩航空
        CX 国泰航空 HX 香港航空 UO 香港快运 HB 大湾区航空 NX 澳门航空 CI 中华航空 BR 长荣航空 JX 星宇航空 IT 台湾虎航 AE 华信航空 B7 立荣航空
        KE 大韩航空 OZ 韩亚航空 7C 济州航空 TW 泰瑞航空 LJ 真航空 ZE 易斯达航空 BX 釜山航空 RS 首尔航空 YP 普莱米亚航空 RF 可依航空 JS 高丽航空
        JL 日本航空 NH 全日空 MM 乐桃航空 GK 捷星日本航空 IJ 春秋航空日本 7G 星悦航空 NU 日本越洋航空 BC 天马航空
        OM 蒙古航空 MR 匈奴航空 SU 俄罗斯航空 S7 西伯利亚航空 U6 乌拉尔航空 HZ 极光航空 FV 俄罗斯国家航空 N4 北风航空 UT 优梯航空 KC 阿斯塔纳航空 DV 斯卡特航空 HY 乌兹别克斯坦航空 J2 阿塞拜疆航空
        SQ 新加坡航空 TR 酷航 MH 马来西亚航空 AK 亚洲航空 D7 亚航长途 OD 巴泽航空 FY 飞萤航空 BI 文莱皇家航空 TG 泰国国际航空 FD 泰国亚洲航空 XJ 泰国亚航长途 SL 泰国狮航 VZ 泰国越捷航空 PG 曼谷航空
        VN 越南航空 VJ 越捷航空 QH 越竹航空 BL 太平洋航空 VU 越旅航空 9G 太阳富国航空 K6 柬埔寨国家航空 KR 柬埔寨航空 QD 景成国际航空 QV 老挝航空 8M 缅甸国际航空 UB 缅甸国家航空
        GA 印尼鹰航 QZ 印尼亚洲航空 JT 狮子航空 ID 巴泽航空 QG 连城航空 PR 菲律宾航空 5J 宿务太平洋航空 Z2 菲律宾亚洲航空 RW 菲律宾皇家航空
        AI 印度航空 6E 靛蓝航空 BG 孟加拉航空 BS 优速孟加拉航空 RA 尼泊尔航空 H9 喜马拉雅航空 B3 不丹航空 KB 不丹皇家航空 UL 斯里兰卡航空 PK 巴基斯坦航空 Q2 马尔代夫航空
        EK 阿联酋航空 EY 阿提哈德航空 QR 卡塔尔航空 G9 阿拉伯航空 FZ 迪拜航空 SV 沙特航空 GF 海湾航空 KU 科威特航空 WY 阿曼航空 W5 马汉航空 IR 伊朗航空 RJ 约旦皇家航空 LY 以色列航空 TK 土耳其航空 PC 飞马航空
        ET 埃塞俄比亚航空 MS 埃及航空 KQ 肯尼亚航空 SA 南非航空 MK 毛里求斯航空 AT 摩洛哥皇家航空 AH 阿尔及利亚航空 DT 安哥拉航空 TC 坦桑尼亚航空
        LH 汉莎航空 BA 英国航空 VS 维珍航空 AF 法国航空 KL 荷兰皇家航空 LX 瑞士国际航空 OS 奥地利航空 AZ 意大利航空 NO 尼奥斯航空 IB 西班牙航空 UX 欧罗巴航空 TP 葡萄牙航空 SK 北欧航空 AY 芬兰航空
        LO 波兰航空 OK 捷克航空 JU 塞尔维亚航空 SN 布鲁塞尔航空 CV 卢森堡货运航空 B2 白俄罗斯航空 A3 爱琴海航空 FI 冰岛航空 EI 爱尔兰航空
        UA 美国联合航空 AA 美国航空 DL 达美航空 HA 夏威夷航空 AS 阿拉斯加航空 AC 加拿大航空 WS 西捷航空 AM 墨西哥航空 LA 南美航空 AV 哥伦比亚航空 CM 巴拿马航空 FX 联邦快递 5X 联合包裹
        QF 澳洲航空 JQ 捷星航空 3K 捷星亚洲航空 VA 维珍澳洲航空 NZ 新西兰航空 FJ 斐济航空 PX 新几内亚航空
        WN 美国西南航空 F9 边疆航空 B6 捷蓝航空 OO 天西航空 MQ 特使航空 G4 忠实航空 SY 太阳国航空 ZW 威斯康星航空 YX 共和航空 YV 梅萨航空 QX 地平线航空 9K 海角航空 PD 波特航空 5T 加拿大北方航空 8T 廷迪航空 PJ 圣皮埃尔航空 F8 天赋航空 TS 加拿大越洋航空 8P 太平洋海岸航空 9M 中央山脉航空 4N 北方航空
        BW 加勒比航空 UP 巴哈马航空 KX 开曼航空 AD 蓝色巴西航空 G3 高尔航空 JJ 南美航空 LP 南美航空 XL 南美航空 4C 南美航空 LR 哥伦比亚航空 2K 哥伦比亚航空 AR 阿根廷航空 OB 玻利维亚航空 H2 智利天空航空 PY 苏里南航空 QL 拉赛尔航空 S6 日出航空
        U2 易捷航空 EC 易捷航空 DS 易捷航空 FR 瑞安航空 RK 瑞安航空 W4 威兹航空 W6 威兹航空 W9 威兹航空 BY 途易航空 OR 途易航空 X3 途易航空 TB 途易航空 DE 神鹰航空 HV 泛航航空 TO 泛航航空 VY 伏林航空 DY 挪威航空 D8 挪威航空 N0 北欧大西洋航空 Z0 北欧大西洋航空
        EW 欧洲之翼航空 EN 多洛米蒂航空 VL 汉莎城市航空 I2 伊比利亚快运航空 NT 加那利航空 S4 亚速尔航空 BT 波罗的海航空 OU 克罗地亚航空 GQ 天空快运航空 KM 马耳他航空 LM 洛根航空 LG 卢森堡航空 GR 奥里尼航空 RO 罗马尼亚航空 FB 保加利亚航空 CY 塞浦路斯航空 4O 黑山航空 BF 法国蜜蜂航空 DX 丹麦航空
        5F 飞一航空 3F 亚美尼亚飞一航空 A9 格鲁吉亚航空 DP 胜利航空 A4 方位角航空 WZ 红翼航空 VF 阿纳多卢航空 XQ 太阳快运航空 T5 土库曼斯坦航空 SZ 索蒙航空 FS 飞狮航空
        ME 中东航空 IA 伊拉克航空 IF 巴格达航空 RB 叙利亚航空 XY 纳斯航空 RX 利雅得航空 J9 半岛航空 OV 萨拉姆航空 B9 伊朗旅游航空 HH 塔班航空 QB 格什姆岛航空 IZ 阿基亚航空 6H 以斯雷航空 R5 约旦航空 FG 阿里亚纳航空 RQ 卡姆航空 IX 印度航空快运 SG 香料航空 QP 阿卡萨航空
        LN 利比亚航空 UZ 布拉克航空 YL 利比亚之翼航空 TU 突尼斯航空 BJ 尼韦尔航空 3O 摩洛哥阿拉伯航空 SM 开罗航空 NP 尼罗河航空 NE 内斯马航空 3T 塔科航空 J4 巴德尔航空 D3 达洛航空 WB 卢旺达航空 UR 乌干达航空 P4 尼日利亚和平航空 HF 科特迪瓦航空 HC 塞内加尔航空 VR 佛得角航空 UU 留尼汪南方航空
        BK 奥凯航空 HD 北海道国际航空 6J 空之子航空 JH 富士梦幻航空 OC 东方空桥航空 8B 翎亚航空 ZA 天翼亚洲航空 MY 婆罗洲航空 ZL 区域快线航空 SB 喀里多尼亚航空 TN 大溪地航空 VT 塔希提航空
        Y4 沃拉里斯航空 Q6 沃拉里斯航空 N3 沃拉里斯航空 UM 津巴布韦航空
        EH 全日空之翼航空 NQ 全日空日本航空 PA 蓝色航空 E4 安特航空 E9 伊比利亚捷航空 XH 查姆航空 F3 阿迪尔航空 WE 帕拉塔航空 IU 超级喷气机航空 VB 愉快空中巴士航空 V7 维罗提航空 A5 法国霍普航空 A0 英国航空 FW 伊别克斯航空 MX 微风航空
        WK 雪绒花航空 4Y 探索航空 3L 阿拉伯航空 DD 皇雀航空 SJ 三佛齐航空 IN 楠航空 XK 科西嘉航空 CS 卓尔航空 IW 飞翼航空 IE 所罗门航空 3C 查塔姆航空 GL 格陵兰航空 4D 西奈航空 XC 克雷顿航空 XR 克雷顿航空 CD 克雷顿航空 RC 大西洋航空 ON 瑙鲁航空 U8 图斯航空 AP 阿尔巴之星航空 FH 自由鸟航空 WF 威德罗航空 HM 塞舌尔航空
        """)

    /// Shorter forms, for the list of an older badge and for the heading, which has room for six characters and the code.
    static let short = table("""
        ADD 亚的斯 DAR 达累斯 EZE 布宜诺斯 CNF 贝洛奥里 UUS 南萨哈林 KRR 克拉斯诺达 CEK 车里雅宾 OGZ 弗拉季高加 AMD 艾哈迈达 BBI 布巴内斯 VTZ 维沙卡帕 MSP 明尼阿波 HPN 怀特普莱 SGF 斯普林菲
        SPI 斯普林菲 BFL 贝克斯菲 FLG 弗拉格斯塔 BFF 斯科茨布 IND 印第安纳 ECP 巴拿马海滩 CRP 科珀斯 PQI 普雷斯克 SLP 波托西 AGU 阿瓜斯 PXM 埃斯孔迪多 FUE 富埃特文 EAS 圣塞瓦斯 LEU 拉塞乌
        PDL 蓬塔德尔加 MST 马斯特里 DBV 杜布罗夫 BTS 布拉迪斯 KRS 克里斯蒂安 KCM 卡赫拉曼 HME 哈西迈萨 SFJ 康克鲁斯 GES 桑托斯将军 CGY 卡加延 YFC 弗雷德里克 YGR 马德莱娜 BWN 斯里巴加湾
        """)

    /// The city of an airport in at most so many characters.
    static func city(_ code: String, longest: Int) -> String? { [airports[code], short[code]].compactMap { $0 }.first { $0.count <= longest } }

    private static func table(_ text: String) -> [String: String] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return Dictionary(uniqueKeysWithValues: stride(from: 0, to: words.count - 1, by: 2).map { (words[$0], words[$0 + 1]) })
    }
}

extension Flight {
    /// Names from the tables above, by code. Whatever they or the font of the badge lack keeps its own name,
    /// and so does a city with more characters than the list of the badge can show.
    public func inChinese(_ font: Set<Character> = badgeFont, longest: Int = Wire.longest) -> Flight {
        func known(_ name: String?) -> String? { name.flatMap { $0.allSatisfy(font.contains) ? $0 : nil } }
        var f = self
        f.city = known(Chinese.city(place, longest: longest)) ?? city
        f.airline = known(number.dropFirst(2).first?.isNumber == true ? Chinese.airlines[String(number.prefix(2))] : nil) ?? airline
        f.stopCity = known(Chinese.airports[stop]) ?? stopCity
        return f
    }
}
