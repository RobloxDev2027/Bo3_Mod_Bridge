#define ZNUM_MAX_EXP 2147483647
#define ZNUM_MIN_EXP -2147483647
#define ZNUM_MAX_MAN 9.999999

function create(man, exp)
{
    return normalize_eq(array(0.0, 0), man, exp);
}

function zero()
{
    return array(0.0, 0);
}

function one()
{
    return array(1.0, 0);
}

function clone(a)
{
    return array(a[0], a[1]);
}

function from_number(n)
{
    return create(n * 1.0, 0);
}

function set_eq(a, man, exp)
{
    a[0] = man;
    a[1] = exp;
    return a;
}

function saturate_eq(a, man)
{
    if (man < 0.0)
        return set_eq(a, -ZNUM_MAX_MAN, ZNUM_MAX_EXP);
    return set_eq(a, ZNUM_MAX_MAN, ZNUM_MAX_EXP);
}

function normalize_eq(a, man, exp)
{
    if (man != man || man - man != 0.0)
        return undefined;
    if (man == 0.0)
        return set_eq(a, 0.0, 0);
    if (exp < ZNUM_MIN_EXP)
        return set_eq(a, 0.0, 0);
    while (man >= 10.0 || man <= -10.0)
    {
        if (exp == ZNUM_MAX_EXP)
            return saturate_eq(a, man);
        man /= 10.0;
        exp++;
    }
    while (man > -1.0 && man < 1.0)
    {
        if (exp == ZNUM_MIN_EXP)
            return set_eq(a, 0.0, 0);
        man *= 10.0;
        exp--;
    }
    return set_eq(a, man, exp);
}

function is_zero(a)
{
    return a[0] == 0.0;
}

function sign(a)
{
    if (a[0] < 0.0)
        return -1;
    if (a[0] > 0.0)
        return 1;
    return 0;
}

function compare(a, b)
{
    sa = sign(a);
    sb = sign(b);
    if (sa != sb)
    {
        if (sa > sb)
            return 1;
        return -1;
    }
    if (sa == 0)
        return 0;
    if (a[1] > b[1])
        return sa;
    if (a[1] < b[1])
        return -sa;
    if (a[0] > b[0])
        return 1;
    if (a[0] < b[0])
        return -1;
    return 0;
}

function eq(a,b) { return compare(a,b) == 0; }
function neq(a,b) { return compare(a,b) != 0; }
function gt(a,b) { return compare(a,b) > 0; }
function gte(a,b) { return compare(a,b) >= 0; }
function lt(a,b) { return compare(a,b) < 0; }
function lte(a,b) { return compare(a,b) <= 0; }

function neg(a)
{
    return array(-a[0], a[1]);
}

function abs(a)
{
    if (a[0] < 0.0)
        return neg(a);
    return clone(a);
}

function scale_down(man, d)
{
    switch (d)
    {
        case 0: return man;
        case 1: return man * 0.1;
        case 2: return man * 0.01;
        case 3: return man * 0.001;
        case 4: return man * 0.0001;
        case 5: return man * 0.00001;
        case 6: return man * 0.000001;
        case 7: return man * 0.0000001;
        case 8: return man * 0.00000001;
    }
    return 0.0;
}

function combine_eq(a, bm, be)
{
    am = a[0];
    ae = a[1];
    if (bm == 0.0)
        return a;
    if (am == 0.0)
        return set_eq(a, bm, be);
    if (ae < be)
    {
        tm = am;
        te = ae;
        am = bm;
        ae = be;
        bm = tm;
        be = te;
    }
    if (ae >= ZNUM_MIN_EXP + 8 && be < ae - 8)
        return set_eq(a, am, ae);
    return normalize_eq(a, am + scale_down(bm, ae - be), ae);
}

function addeq(a,b) { return combine_eq(a,b[0],b[1]); }
function subeq(a,b) { return combine_eq(a,-b[0],b[1]); }

function muleq(a,b)
{
    man = a[0] * b[0];
    if (man == 0.0)
        return set_eq(a,0.0,0);
    ea = a[1];
    eb = b[1];
    if (man >= 10.0 || man <= -10.0)
    {
        man /= 10.0;
        if (ea < ZNUM_MAX_EXP)
            ea++;
        else if (eb < ZNUM_MAX_EXP)
            eb++;
        else
            return saturate_eq(a,man);
    }
    if (eb > 0 && ea > ZNUM_MAX_EXP - eb)
        return saturate_eq(a,man);
    if (eb < 0 && ea < ZNUM_MIN_EXP - eb)
        return set_eq(a,0.0,0);
    return normalize_eq(a,man,ea + eb);
}

function diveq(a,b)
{
    if (b[0] == 0.0)
        return undefined;
    if (a[0] == 0.0)
        return a;
    man = a[0] / b[0];
    ea = a[1];
    eb = b[1];
    if (man > -1.0 && man < 1.0)
    {
        man *= 10.0;
        if (ea > ZNUM_MIN_EXP)
            ea--;
        else if (eb < ZNUM_MAX_EXP)
            eb++;
        else
            return set_eq(a,0.0,0);
    }
    if (eb < 0 && ea > ZNUM_MAX_EXP + eb)
        return saturate_eq(a,man);
    if (eb > 0 && ea < ZNUM_MIN_EXP + eb)
        return set_eq(a,0.0,0);
    return normalize_eq(a,man,ea - eb);
}

function add(a,b) { return addeq(clone(a),b); }
function sub(a,b) { return subeq(clone(a),b); }
function mul(a,b) { return muleq(clone(a),b); }
function div(a,b) { return diveq(clone(a),b); }
function reciprocal(a) { return div(one(),a); }

function pow_int(a,p)
{
    result = one();
    base = clone(a);
    if (p < 0)
    {
        base = reciprocal(base);
        if (!isdefined(base))
            return undefined;
        if (p == -2147483647 - 1)
        {
            result = clone(base);
            p = 2147483647;
        }
        else
            p = -p;
    }
    while (p > 0)
    {
        if ((p & 1) != 0)
            result = muleq(result,base);
        p = p >> 1;
        if (p > 0)
            base = muleq(base,base);
    }
    return result;
}

function min(a,b)
{
    if (lte(a,b))
        return clone(a);
    return clone(b);
}

function max(a,b)
{
    if (gte(a,b))
        return clone(a);
    return clone(b);
}

function clamp(a,lo,hi)
{
    if (gt(lo,hi))
        return undefined;
    if (lt(a,lo))
        return clone(lo);
    if (gt(a,hi))
        return clone(hi);
    return clone(a);
}

function to_int(a)
{
    if (a[0] == 0.0 || a[1] < 0)
        return 0;
    man = a[0];
    exp = a[1];
    if (exp > 9)
    {
        if (man < 0.0)
            return -2147483647 - 1;
        return 2147483647;
    }
    while (exp > 0)
    {
        man *= 10.0;
        exp--;
    }
    if (man >= 2147483648.0)
        return 2147483647;
    if (man <= -2147483648.0)
        return -2147483647 - 1;
    return int(man);
}

function decimal_text(n)
{
    scaled = int(n * 100.0 + 0.5);
    whole = int(scaled / 100);
    frac = scaled % 100;
    if (frac == 0)
        return "" + whole;
    if (frac % 10 == 0)
        return whole + "." + int(frac / 10);
    if (frac < 10)
        return whole + ".0" + frac;
    return whole + "." + frac;
}

function format_exponent(e)
{
    prefix = "";
    if (e < 0)
    {
        prefix = "-";
        e = -e;
    }
    if (e < 1000)
        return prefix + e;
    if (e < 1000000)
        return prefix + decimal_text(e / 1000.0) + "k";
    if (e < 1000000000)
        return prefix + decimal_text(e / 1000000.0) + "M";
    whole = int(e / 1000000000);
    frac = int((e % 1000000000) / 1000000);
    pad = "";
    if (frac < 100)
        pad = "0";
    if (frac < 10)
        pad = "00";
    return prefix + whole + "." + pad + frac + "B";
}

function scientific_text(a,compact)
{
    if (is_zero(a))
        return "0";
    man = a[0];
    exp = a[1];
    prefix = "";
    if (man < 0.0)
    {
        prefix = "-";
        man = -man;
    }
    if (man >= 9.995)
    {
        if (exp < ZNUM_MAX_EXP)
        {
            man = 1.0;
            exp++;
        }
        else
            man = 9.99;
    }
    if (compact)
        return prefix + decimal_text(man) + "e" + format_exponent(exp);
    return prefix + decimal_text(man) + "e" + exp;
}

function format_scientific(a) { return scientific_text(a,false); }

function format(a)
{
    if (is_zero(a))
        return "0";
    man = a[0];
    exp = a[1];
    prefix = "";
    if (man < 0.0)
    {
        prefix = "-";
        man = -man;
    }
    if (exp < 0 || exp >= 66)
        return scientific_text(a,true);
    if (exp < 3)
    {
        while (exp > 0)
        {
            man *= 10.0;
            exp--;
        }
        return prefix + decimal_text(man);
    }
    group = int(exp / 3);
    rem = exp % 3;
    if (rem == 1)
        man *= 10.0;
    else if (rem == 2)
        man *= 100.0;
    if (man >= 999.995)
    {
        man = 1.0;
        group++;
    }
    suffix = array("","k","M","B","T","Qa","Qi","Sx","Sp","Oc","No","Dc","UDc","DDc","TDc","QaDc","QiDc","SxDc","SpDc","OcDc","NoDc","Vg");
    if (group >= suffix.size)
        return scientific_text(a,true);
    return prefix + decimal_text(man) + suffix[group];
}

function encode(a)
{
    return array(a[0],a[1]);
}

function decode(man,exp)
{
    return create(man,exp);
}
