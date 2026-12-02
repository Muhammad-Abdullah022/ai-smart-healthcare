"""Cities of Pakistan: spelling clean-up and distances, so doctors are shown nearest first.

The doctor list covers many small Punjab towns with only one or two doctors. When the user's own city
has no doctor of the needed specialty, the nearest cities are used instead of a random one.
Coordinates are approximate city centres (good to a few kilometres), enough for "nearest first".
"""
import difflib
import math

# City -> (latitude, longitude)
CITY_COORDS: dict[str, tuple[float, float]] = {
    # Punjab — every city in the doctor list
    "Lahore": (31.5204, 74.3587), "Multan": (30.1575, 71.5249), "Sahiwal": (30.6682, 73.1114),
    "Bahawalpur": (29.3956, 71.6836), "Rahim Yar Khan": (28.4202, 70.2952), "Gujranwala": (32.1877, 74.1945),
    "Dera Ghazi Khan": (30.0459, 70.6403), "Gujrat": (32.5731, 74.0789), "Sialkot": (32.4945, 74.5229),
    "Faisalabad": (31.4504, 73.1350), "Rawalpindi": (33.5651, 73.0169), "Lodhran": (29.5339, 71.6324),
    "Bhakkar": (31.6253, 71.0657), "Jhang": (31.2681, 72.3181), "Sheikhupura": (31.7167, 73.9850),
    "Sadiqabad": (28.3091, 70.1265), "Layyah": (30.9693, 70.9428), "Haroonabad": (29.6100, 73.1361),
    "Talagang": (32.9287, 72.4155), "Alipur": (29.3820, 70.9110), "Kabirwala": (30.4068, 71.8667),
    "Hasilpur": (29.6967, 72.5542), "Samundri": (31.0639, 72.9525), "Taxila": (33.7463, 72.8397),
    "Muzaffargarh": (30.0736, 71.1805), "Bahawalnagar": (29.9987, 73.2536), "Murree": (33.9070, 73.3943),
    "Chishtian": (29.7971, 72.8577), "Okara": (30.8138, 73.4534), "Pakpattan": (30.3436, 73.3870),
    "Ahmedpur East": (29.1430, 71.2597), "Chiniot": (31.7200, 72.9789), "Hafizabad": (32.0709, 73.6880),
    "Sargodha": (32.0836, 72.6711), "Attock": (33.7667, 72.3667), "Narowal": (32.1020, 74.8730),
    "Wazirabad": (32.4426, 74.1200), "Vehari": (30.0445, 72.3556), "Kahror Pakka": (29.6243, 71.9160),
    "Yazman": (29.1212, 71.7446), "Jalalpur Pirwala": (29.5050, 71.2220), "Pindi Gheb": (33.2400, 72.2650),
    "Gujar Khan": (33.2539, 73.3044), "Daska": (32.3243, 74.3500), "Fateh Jang": (33.5650, 72.6400),
    "Jampur": (29.6420, 70.5952), "Khanpur": (28.6453, 70.6567), "Piplan": (32.2860, 71.3640),
    "Kot Radha Kishan": (31.1700, 74.1000), "Mianwali": (32.5839, 71.5370), "Pasrur": (32.2628, 74.6630),
    "Mandi Bahauddin": (32.5861, 73.4917), "Khanewal": (30.3017, 71.9321), "Kamoke": (31.9744, 74.2240),
    "Pattoki": (31.0250, 73.8480), "Sharaqpur": (31.4630, 74.1000), "Shujabad": (29.8770, 71.2930),
    "Sohawa": (33.1100, 73.4230),
    # Other Punjab towns people often type
    "Kasur": (31.1187, 74.4508), "Jhelum": (32.9425, 73.7257), "Chakwal": (32.9328, 72.8630),
    "Khushab": (32.2967, 72.3525), "Toba Tek Singh": (30.9709, 72.4826), "Rajanpur": (29.1044, 70.3301),
    "Nankana Sahib": (31.4500, 73.7100), "Burewala": (30.1667, 72.6500), "Kamalia": (30.7271, 72.6457),
    "Jaranwala": (31.3333, 73.4167), "Gojra": (31.1500, 72.6833), "Kharian": (32.8100, 73.8650),
    "Mian Channu": (30.4400, 72.3540), "Arifwala": (30.2900, 73.0650), "Depalpur": (30.6700, 73.6550),
    "Muridke": (31.8020, 74.2550), "Bhalwal": (32.2650, 72.9000),
    # Rest of Pakistan
    "Islamabad": (33.6844, 73.0479), "Karachi": (24.8607, 67.0011), "Peshawar": (34.0151, 71.5249),
    "Quetta": (30.1798, 66.9750), "Hyderabad": (25.3960, 68.3578), "Sukkur": (27.7052, 68.8574),
    "Larkana": (27.5600, 68.2264), "Nawabshah": (26.2442, 68.4100), "Abbottabad": (34.1688, 73.2215),
    "Mardan": (34.2010, 72.0400), "Mingora": (34.7717, 72.3600), "Dera Ismail Khan": (31.8314, 70.9019),
    "Bannu": (32.9889, 70.6056), "Kohat": (33.5869, 71.4414), "Mirpur": (33.1478, 73.7518),
    "Muzaffarabad": (34.3700, 73.4711), "Gilgit": (35.9208, 74.3080),
}

# Short forms, old names and Urdu spellings -> city name
ALIASES: dict[str, str] = {
    "lhr": "Lahore", "lahor": "Lahore", "لاہور": "Lahore",
    "isb": "Islamabad", "islamabad capital territory": "Islamabad", "ict": "Islamabad", "اسلام آباد": "Islamabad",
    "pindi": "Rawalpindi", "rwp": "Rawalpindi", "راولپنڈی": "Rawalpindi",
    "khi": "Karachi", "کراچی": "Karachi",
    "fsd": "Faisalabad", "lyallpur": "Faisalabad", "faisal abad": "Faisalabad", "فیصل آباد": "Faisalabad",
    "mul": "Multan", "ملتان": "Multan",
    "gujranwal": "Gujranwala", "گوجرانوالہ": "Gujranwala",
    "سیالکوٹ": "Sialkot", "بہاولپور": "Bahawalpur", "پشاور": "Peshawar", "کوئٹہ": "Quetta",
    "dg khan": "Dera Ghazi Khan", "d g khan": "Dera Ghazi Khan", "d.g. khan": "Dera Ghazi Khan",
    "d.g.khan": "Dera Ghazi Khan", "dgk": "Dera Ghazi Khan", "ڈیرہ غازی خان": "Dera Ghazi Khan",
    "di khan": "Dera Ismail Khan", "d i khan": "Dera Ismail Khan", "d.i. khan": "Dera Ismail Khan",
    "d.i.khan": "Dera Ismail Khan",
    "ryk": "Rahim Yar Khan", "rahimyar khan": "Rahim Yar Khan", "rahim yar khan": "Rahim Yar Khan",
    "mandi bahaudin": "Mandi Bahauddin", "m.b.din": "Mandi Bahauddin", "mb din": "Mandi Bahauddin",
    "mbdin": "Mandi Bahauddin",
    "tts": "Toba Tek Singh", "t.t. singh": "Toba Tek Singh", "tt singh": "Toba Tek Singh",
    "ahmadpur east": "Ahmedpur East", "ahmedpur": "Ahmedpur East",
    "swat": "Mingora", "d.i khan": "Dera Ismail Khan",
}

_KEYS = {name.lower(): name for name in CITY_COORDS}
_DROP = (", pakistan", " pakistan", ", punjab", " punjab", " district", " city", " cantt", " cantonment")


def resolve_city(text: str | None) -> str | None:
    """Clean up what the user typed ("lhr", "Lahore, Pakistan", "فیصل آباد") into a known city name.

    Returns None for an empty value. Unknown cities are returned as typed (title case), so a city that is
    not in the coordinates list still filters the doctor list by its own name.
    """
    if not text or not text.strip():
        return None
    low = " ".join(text.strip().lower().split())
    for d in _DROP:
        if low.endswith(d):
            low = low[: -len(d)].strip(" ,")
    if low in ALIASES:
        return ALIASES[low]
    if low in _KEYS:
        return _KEYS[low]
    # "Model Town, Lahore" -> Lahore (longest known name inside the text wins)
    inside = [name for key, name in _KEYS.items() if len(key) > 3 and f" {key} " in f" {low.replace(',', ' ')} "]
    if inside:
        return max(inside, key=len)
    close = difflib.get_close_matches(low, list(_KEYS), n=1, cutoff=0.85)
    if close:
        return _KEYS[close[0]]
    return text.strip().title()


def coords(city: str | None) -> tuple[float, float] | None:
    if not city:
        return None
    return CITY_COORDS.get(resolve_city(city) or "")


def distance_km(a: str | None, b: str | None) -> float | None:
    """Straight-line distance between two cities, or None if either is unknown."""
    pa, pb = coords(a), coords(b)
    if pa is None or pb is None:
        return None
    if pa == pb:
        return 0.0
    lat1, lon1, lat2, lon2 = map(math.radians, (*pa, *pb))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return round(2 * 6371 * math.asin(math.sqrt(h)), 1)
