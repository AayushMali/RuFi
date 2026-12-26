use chrono::{DateTime, Datelike, NaiveDate, NaiveDateTime, NaiveTime, TimeZone, Utc};
use regex::Regex;
use rust_decimal::Decimal;
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::str::FromStr;
use std::sync::OnceLock;

#[derive(Debug, Serialize, Clone)]
pub struct ParsedSmsCandidate {
    pub index: usize,
    pub raw_text: String,
    pub raw_sms_hash: String,
    pub status: String, // "parsed" | "partial" | "unrecognized"
    pub amount: Option<Decimal>,
    pub direction: Option<String>, // "debit" | "credit"
    pub bank_name: Option<String>,
    pub masked_account: Option<String>,
    pub counterparty: Option<String>,
    pub transaction_date: Option<String>,
    pub transaction_time: Option<String>,
    pub occurred_at: Option<DateTime<Utc>>,
    pub reference_id: Option<String>,
    pub available_balance: Option<Decimal>,
    pub description: String,
    pub warnings: Vec<String>,
}

struct SmsRegexes {
    amount: Regex,
    debit: Regex,
    credit: Regex,
    masked_account: Regex,
    ref_id: Regex,
    avl_bal: Regex,
    date: Regex,
    time: Regex,
    counterparty_to: Regex,
    counterparty_from: Regex,
    vpa: Regex,
}

fn regexes() -> &'static SmsRegexes {
    static RE: OnceLock<SmsRegexes> = OnceLock::new();
    RE.get_or_init(|| SmsRegexes {
        amount: Regex::new(
            r"(?i)(?:rs\.?|inr|₹)\s*([0-9]{1,3}(?:,[0-9]{2,3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)",
        )
        .unwrap(),
        debit: Regex::new(r"(?i)\b(debited|spent|paid|withdrawn|sent|deducted|dr\.?)\b").unwrap(),
        credit: Regex::new(r"(?i)\b(credited|received|deposited|refunded|cr\.?)\b").unwrap(),
        masked_account: Regex::new(
            r"(?i)(?:a/c|acct|account|card)\s*(?:no\.?\s*)?(?:ending\s*(?:with\s*)?)?([xX*]{2,}[0-9]{3,6}|\*[0-9]{3,6}|[xX*]{0,4}[0-9]{4})",
        )
        .unwrap(),
        ref_id: Regex::new(
            r"(?i)(?:upi\s*ref(?:\s*no\.?)?|upi[:\s#-]+|utr|ref(?:\s*no\.?)?|imps\s*ref(?:\s*no\.?)?|txn\s*id)[:\s#-]*([a-zA-Z0-9]{6,32})",
        )
        .unwrap(),
        avl_bal: Regex::new(
            r"(?i)(?:avl\.?\s*bal(?:ance)?|available\s*bal(?:ance)?|bal(?:ance)?)[:\s]*(?:rs\.?|inr|₹)?\s*([0-9]{1,3}(?:,[0-9]{2,3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)",
        )
        .unwrap(),
        date: Regex::new(
            r"(?i)\b([0-9]{2}[-/][0-9]{2}[-/][0-9]{2,4}|[0-9]{4}[-/][0-9]{2}[-/][0-9]{2}|[0-9]{1,2}[-\s]+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[-\s]+[0-9]{2,4})\b",
        )
        .unwrap(),
        time: Regex::new(r"(?i)\b([0-9]{1,2}:[0-9]{2}(?::[0-9]{2})?(?:\s*(?:am|pm))?)\b").unwrap(),
        counterparty_to: Regex::new(
            r"(?i)(?:\btowards\s+(?:upi\s+)?payment\s+to|\bpaid\s+to|\btransfer\s+to|\bto)\s+([A-Za-z0-9 &._-]{2,40}?)(?:\.|,|\s+on|\s+ref|\s+upi|\s+avl|$)",
        )
        .unwrap(),
        counterparty_from: Regex::new(
            r"(?i)\bfrom\s+([A-Za-z0-9 &._-]{2,40}?)(?:\.|,|\s+on|\s+ref|\s+through|\s+avl|$)",
        )
        .unwrap(),
        vpa: Regex::new(r"(?i)\b([a-zA-Z0-9._-]+@[a-zA-Z0-9]+)\b").unwrap(),
    })
}

pub fn split_sms_messages(raw_input: &str) -> Vec<String> {
    let normalized = raw_input.replace("\r\n", "\n");
    let mut blocks: Vec<String> = Vec::new();
    let mut current: Vec<String> = Vec::new();

    for line in normalized.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            if !current.is_empty() {
                blocks.push(current.join(" "));
                current.clear();
            }
        } else {
            if !current.is_empty()
                && (trimmed.to_lowercase().starts_with("your a/c")
                    || trimmed.to_lowercase().starts_with("inr ")
                    || trimmed.to_lowercase().starts_with("rs.")
                    || trimmed.to_lowercase().starts_with("dear "))
            {
                blocks.push(current.join(" "));
                current.clear();
            }
            current.push(trimmed.to_string());
        }
    }
    if !current.is_empty() {
        blocks.push(current.join(" "));
    }
    blocks
}

fn hash_sms(text: &str) -> String {
    let normalized = text
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .to_lowercase();
    let mut hasher = Sha256::new();
    hasher.update(normalized.as_bytes());
    hex::encode(hasher.finalize())
}

fn detect_bank_name(text: &str) -> Option<String> {
    let lower = text.to_lowercase();
    let banks = [
        ("hdfc", "HDFC Bank"),
        ("sbi", "SBI"),
        ("state bank", "SBI"),
        ("icici", "ICICI Bank"),
        ("axis", "Axis Bank"),
        ("kotak", "Kotak Mahindra Bank"),
        ("idfc", "IDFC First Bank"),
        ("indusind", "IndusInd Bank"),
        ("yes bank", "Yes Bank"),
        ("pnb", "Punjab National Bank"),
        ("canara", "Canara Bank"),
        ("bank of baroda", "Bank of Baroda"),
        ("bob", "Bank of Baroda"),
        ("federal", "Federal Bank"),
        ("paytm", "Paytm Payments Bank"),
    ];
    for (needle, label) in banks {
        if lower.contains(needle) {
            return Some(label.to_string());
        }
    }
    None
}

fn parse_decimal(raw: &str) -> Option<Decimal> {
    let cleaned = raw.replace(',', "");
    Decimal::from_str(cleaned.trim()).ok()
}

fn parse_date_str(raw: &str) -> Option<NaiveDate> {
    let normalized = raw.trim().replace('/', "-");
    let formats = [
        "%d-%m-%Y",
        "%d-%m-%y",
        "%Y-%m-%d",
        "%d-%b-%Y",
        "%d-%b-%y",
        "%d %b %Y",
        "%d %b %y",
        "%d-%B-%Y",
        "%d %B %Y",
    ];
    for fmt in formats {
        if let Ok(d) = NaiveDate::parse_from_str(&normalized, fmt) {
            if d.year() < 100 {
                return d.with_year(2000 + d.year());
            }
            return Some(d);
        }
    }
    None
}

fn parse_time_str(raw: &str) -> Option<NaiveTime> {
    let trimmed = raw.trim().to_uppercase();
    let formats = ["%H:%M:%S", "%H:%M", "%I:%M:%S %p", "%I:%M %p", "%I:%M%p"];
    for fmt in formats {
        if let Ok(t) = NaiveTime::parse_from_str(&trimmed, fmt) {
            return Some(t);
        }
    }
    None
}

fn build_occurred_at(date_str: Option<&str>, time_str: Option<&str>) -> Option<DateTime<Utc>> {
    let date = date_str.and_then(parse_date_str)?;
    let time = time_str
        .and_then(parse_time_str)
        .unwrap_or_else(|| NaiveTime::from_hms_opt(12, 0, 0).unwrap());
    let naive = NaiveDateTime::new(date, time);
    Some(Utc.from_utc_datetime(&naive))
}

fn is_valid_counterparty(candidate: &str) -> bool {
    let lower = candidate.trim().to_lowercase();
    !lower.is_empty()
        && !lower.starts_with("rs")
        && !lower.starts_with("inr")
        && !lower.starts_with('₹')
        && !lower.chars().next().is_some_and(|c| c.is_ascii_digit())
        && !["neft", "imps", "upi", "rtgs"].contains(&lower.as_str())
}

pub fn parse_single_sms(index: usize, raw_text: &str) -> ParsedSmsCandidate {
    let re = regexes();
    let text = raw_text.trim().to_string();
    let raw_sms_hash = hash_sms(&text);

    let amount = re
        .amount
        .captures(&text)
        .and_then(|c| c.get(1))
        .and_then(|m| parse_decimal(m.as_str()));

    let has_debit = re.debit.is_match(&text);
    let has_credit = re.credit.is_match(&text);
    let direction = match (has_debit, has_credit) {
        (true, false) => Some("debit".to_string()),
        (false, true) => Some("credit".to_string()),
        (true, true) => {
            let d_pos = re.debit.find(&text).map(|m| m.start()).unwrap_or(usize::MAX);
            let c_pos = re.credit.find(&text).map(|m| m.start()).unwrap_or(usize::MAX);
            if d_pos <= c_pos {
                Some("debit".to_string())
            } else {
                Some("credit".to_string())
            }
        }
        (false, false) => None,
    };

    let bank_name = detect_bank_name(&text);
    let masked_account = re
        .masked_account
        .captures(&text)
        .and_then(|c| c.get(1))
        .map(|m| m.as_str().to_uppercase());

    let reference_id = re
        .ref_id
        .captures(&text)
        .and_then(|c| c.get(1))
        .map(|m| m.as_str().to_string());

    let available_balance = re
        .avl_bal
        .captures(&text)
        .and_then(|c| c.get(1))
        .and_then(|m| parse_decimal(m.as_str()));

    let transaction_date = re
        .date
        .captures(&text)
        .and_then(|c| c.get(1))
        .map(|m| m.as_str().to_string());

    let transaction_time = re
        .time
        .captures(&text)
        .and_then(|c| c.get(1))
        .map(|m| m.as_str().to_string());

    let occurred_at = build_occurred_at(transaction_date.as_deref(), transaction_time.as_deref());

    let counterparty = re
        .counterparty_to
        .captures(&text)
        .and_then(|c| c.get(1))
        .map(|m| m.as_str().trim().to_string())
        .filter(|s| is_valid_counterparty(s))
        .or_else(|| {
            re.counterparty_from
                .captures_iter(&text)
                .filter_map(|c| c.get(1).map(|m| m.as_str().trim().to_string()))
                .find(|s| is_valid_counterparty(s))
        })
        .or_else(|| {
            re.vpa
                .captures(&text)
                .and_then(|c| c.get(1))
                .map(|m| m.as_str().to_string())
        });

    let mut warnings = Vec::new();
    if amount.is_none() {
        warnings.push("Could not identify transaction amount".to_string());
    }
    if direction.is_none() {
        warnings.push("Could not identify debit or credit direction".to_string());
    }
    if masked_account.is_none() {
        warnings.push("Account number not detected; please select an account".to_string());
    }

    let status = match (amount.is_some(), direction.is_some()) {
        (true, true) => {
            if masked_account.is_some() {
                "parsed".to_string()
            } else {
                "partial".to_string()
            }
        }
        (true, false) | (false, true) => "partial".to_string(),
        (false, false) => "unrecognized".to_string(),
    };

    let description = match (&direction, &counterparty) {
        (Some(dir), Some(cp)) if dir == "debit" => format!("Payment to {cp}"),
        (Some(dir), Some(cp)) if dir == "credit" => format!("Received from {cp}"),
        (Some(dir), None) if dir == "debit" => "Bank Debit".to_string(),
        (Some(dir), None) if dir == "credit" => "Bank Credit".to_string(),
        _ => "Unrecognized SMS".to_string(),
    };

    ParsedSmsCandidate {
        index,
        raw_text: text,
        raw_sms_hash,
        status,
        amount,
        direction,
        bank_name,
        masked_account,
        counterparty,
        transaction_date,
        transaction_time,
        occurred_at,
        reference_id,
        available_balance,
        description,
        warnings,
    }
}

pub fn parse_multi_sms(raw_input: &str) -> Vec<ParsedSmsCandidate> {
    split_sms_messages(raw_input)
        .into_iter()
        .enumerate()
        .map(|(idx, msg)| parse_single_sms(idx, &msg))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::Datelike;
    use rust_decimal_macros::dec;

    #[test]
    fn parses_multiple_indian_bank_sms_messages() {
        let input = "\
Your A/c XX1234 is debited by Rs.450.00 towards UPI payment to Rahul.
Your A/c XX5678 is credited with Rs.5000.00 through NEFT.
Your A/c XX1234 is debited by Rs.120.00 towards UPI payment.";

        let results = parse_multi_sms(input);
        assert_eq!(results.len(), 3);

        assert_eq!(results[0].amount, Some(dec!(450.00)));
        assert_eq!(results[0].direction.as_deref(), Some("debit"));
        assert_eq!(results[0].masked_account.as_deref(), Some("XX1234"));
        assert_eq!(results[0].counterparty.as_deref(), Some("Rahul"));
        assert_eq!(results[0].status, "parsed");

        assert_eq!(results[1].amount, Some(dec!(5000.00)));
        assert_eq!(results[1].direction.as_deref(), Some("credit"));
        assert_eq!(results[1].masked_account.as_deref(), Some("XX5678"));
        assert!(results[1].counterparty.is_none());

        assert_eq!(results[2].amount, Some(dec!(120.00)));
        assert_eq!(results[2].direction.as_deref(), Some("debit"));
        assert_eq!(results[2].masked_account.as_deref(), Some("XX1234"));
        assert!(results[2].counterparty.is_none());
    }

    #[test]
    fn parses_hdfc_and_sbi_formats_with_ref_and_balance_and_occurred_at() {
        let input = "\
HDFC Bank: INR 1,250.50 debited from A/c **4321 on 01-12-2026 14:30:00 to Zomato. UPI Ref No 635241897654. Avl Bal INR 18,749.50.

Dear SBI User, your A/c X9876 is credited by Rs.45,000.00 on 02/12/2026 by NEFT from ACME CORP. Ref: UTR99887766. Avl Bal Rs.62,400.00";

        let results = parse_multi_sms(input);
        assert_eq!(results.len(), 2);

        assert_eq!(results[0].bank_name.as_deref(), Some("HDFC Bank"));
        assert_eq!(results[0].amount, Some(dec!(1250.50)));
        assert_eq!(results[0].direction.as_deref(), Some("debit"));
        assert_eq!(results[0].masked_account.as_deref(), Some("**4321"));
        assert_eq!(results[0].reference_id.as_deref(), Some("635241897654"));
        assert_eq!(results[0].available_balance, Some(dec!(18749.50)));
        let dt0 = results[0].occurred_at.expect("occurred_at must be parsed");
        assert_eq!((dt0.year(), dt0.month(), dt0.day()), (2026, 12, 1));

        assert_eq!(results[1].bank_name.as_deref(), Some("SBI"));
        assert_eq!(results[1].amount, Some(dec!(45000.00)));
        assert_eq!(results[1].direction.as_deref(), Some("credit"));
        assert_eq!(results[1].counterparty.as_deref(), Some("ACME CORP"));
        assert_eq!(results[1].reference_id.as_deref(), Some("UTR99887766"));
        let dt1 = results[1].occurred_at.expect("occurred_at must be parsed");
        assert_eq!((dt1.year(), dt1.month(), dt1.day()), (2026, 12, 2));
    }

    #[test]
    fn parses_dd_mon_yy_and_upi_colon_ref() {
        let input = "Axis Bank: INR 799.00 debited from A/c XX9001 on 03-Dec-26. UPI:998811223344.";
        let res = parse_single_sms(0, input);
        assert_eq!(res.bank_name.as_deref(), Some("Axis Bank"));
        assert_eq!(res.transaction_date.as_deref(), Some("03-Dec-26"));
        assert_eq!(res.reference_id.as_deref(), Some("998811223344"));
        let dt = res.occurred_at.expect("DD-Mon-YY must parse into occurred_at");
        assert_eq!((dt.year(), dt.month(), dt.day()), (2026, 12, 3));
    }

    #[test]
    fn flags_unrecognized_message_without_inventing_fields() {
        let results = parse_multi_sms("Hey bro, send me 500 for yesterday's movie tickets!");
        assert_eq!(results.len(), 1);
        assert_eq!(results[0].status, "unrecognized");
        assert!(results[0].amount.is_none());
        assert!(results[0].direction.is_none());
        assert!(results[0].masked_account.is_none());
        assert!(results[0].occurred_at.is_none());
    }
}
