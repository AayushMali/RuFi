use rust_decimal::Decimal;
use rust_decimal_macros::dec;
use serde::Serialize;
use std::collections::HashMap;
use uuid::Uuid;

use crate::{error::AppError, models::BudgetAllocation};

pub fn validate_allocations(allocations: &[BudgetAllocation]) -> Result<(), AppError> {
    if allocations.is_empty() {
        return Err(AppError::BadRequest(
            "Budget rule must contain at least one allocation bucket".to_string(),
        ));
    }
    let mut sum = Decimal::ZERO;
    for item in allocations {
        if item.bucket.trim().is_empty() {
            return Err(AppError::BadRequest(
                "Allocation bucket name cannot be empty".to_string(),
            ));
        }
        if item.percentage < Decimal::ZERO || item.percentage > dec!(100) {
            return Err(AppError::BadRequest(format!(
                "Invalid percentage {} for bucket {}",
                item.percentage, item.bucket
            )));
        }
        sum += item.percentage;
    }
    if sum != dec!(100) {
        return Err(AppError::BadRequest(format!(
            "Allocation percentages must sum to 100%, got {sum}%"
        )));
    }
    Ok(())
}

pub fn compute_equal_splits(
    total_amount: Decimal,
    participants: &[Uuid],
) -> Result<Vec<(Uuid, Decimal)>, AppError> {
    if total_amount <= Decimal::ZERO {
        return Err(AppError::BadRequest(
            "Total amount must be greater than zero".to_string(),
        ));
    }
    if participants.is_empty() {
        return Err(AppError::BadRequest(
            "At least one participant is required".to_string(),
        ));
    }
    let mut seen = std::collections::HashSet::with_capacity(participants.len());
    for uid in participants {
        if !seen.insert(*uid) {
            return Err(AppError::BadRequest(
                "Duplicate participant in split".to_string(),
            ));
        }
    }
    let count = Decimal::from(participants.len() as u64);
    let base_share = (total_amount / count).round_dp_with_strategy(
        2,
        rust_decimal::RoundingStrategy::ToZero,
    );
    let remainder = total_amount - (base_share * count);
    let paise_step = dec!(0.01);
    let mut extra_paise = (remainder / paise_step)
        .round_dp(0)
        .to_string()
        .parse::<i64>()
        .unwrap_or(0);

    let mut splits = Vec::with_capacity(participants.len());
    for uid in participants {
        let mut share = base_share;
        if extra_paise > 0 {
            share += paise_step;
            extra_paise -= 1;
        }
        splits.push((*uid, share));
    }
    Ok(splits)
}

pub fn validate_custom_splits(
    total_amount: Decimal,
    splits: &[(Uuid, Decimal)],
) -> Result<(), AppError> {
    if total_amount <= Decimal::ZERO {
        return Err(AppError::BadRequest(
            "Total amount must be greater than zero".to_string(),
        ));
    }
    if splits.is_empty() {
        return Err(AppError::BadRequest(
            "At least one participant split is required".to_string(),
        ));
    }
    let mut seen = std::collections::HashSet::with_capacity(splits.len());
    for (uid, _) in splits {
        if !seen.insert(*uid) {
            return Err(AppError::BadRequest(
                "Duplicate participant in custom split".to_string(),
            ));
        }
    }
    let mut sum = Decimal::ZERO;
    for (_, amt) in splits {
        if *amt < Decimal::ZERO {
            return Err(AppError::BadRequest(
                "Split share cannot be negative".to_string(),
            ));
        }
        sum += *amt;
    }
    if sum != total_amount {
        return Err(AppError::BadRequest(format!(
            "Custom split shares ({sum}) must equal total expense amount ({total_amount})"
        )));
    }
    Ok(())
}

#[derive(Debug, Clone)]
pub struct ExpenseBalanceInput {
    pub paid_by_user_id: Uuid,
    pub total_amount: Decimal,
    pub splits: Vec<(Uuid, Decimal)>,
}

#[derive(Debug, Clone)]
pub struct SettlementBalanceInput {
    pub from_user_id: Uuid,
    pub to_user_id: Uuid,
    pub amount: Decimal,
}

#[derive(Debug, Serialize, Clone)]
pub struct MemberNetBalance {
    pub user_id: Uuid,
    pub net_balance: Decimal, // >0: owed to user; <0: user owes squad
}

#[derive(Debug, Serialize, Clone)]
pub struct SimplifiedTransfer {
    pub from_user_id: Uuid,
    pub to_user_id: Uuid,
    pub amount: Decimal,
}

#[derive(Debug, Serialize, Clone)]
pub struct SquadBalanceReport {
    pub member_balances: Vec<MemberNetBalance>,
    pub simplified_transfers: Vec<SimplifiedTransfer>,
}

pub fn compute_squad_balances(
    member_ids: &[Uuid],
    expenses: &[ExpenseBalanceInput],
    settlements: &[SettlementBalanceInput],
) -> SquadBalanceReport {
    let mut net: HashMap<Uuid, Decimal> = member_ids.iter().map(|id| (*id, Decimal::ZERO)).collect();

    for exp in expenses {
        *net.entry(exp.paid_by_user_id).or_insert(Decimal::ZERO) += exp.total_amount;
        for (uid, share) in &exp.splits {
            *net.entry(*uid).or_insert(Decimal::ZERO) -= *share;
        }
    }

    // Settlement: from_user paid to_user, reducing from_user's debt and to_user's receivable
    for stl in settlements {
        *net.entry(stl.from_user_id).or_insert(Decimal::ZERO) += stl.amount;
        *net.entry(stl.to_user_id).or_insert(Decimal::ZERO) -= stl.amount;
    }

    let mut member_balances: Vec<MemberNetBalance> = net
        .iter()
        .map(|(uid, bal)| MemberNetBalance {
            user_id: *uid,
            net_balance: bal.round_dp(2),
        })
        .collect();
    member_balances.sort_by(|a, b| b.net_balance.cmp(&a.net_balance));

    // Greedy debt simplification
    let mut creditors: Vec<(Uuid, Decimal)> = member_balances
        .iter()
        .filter(|m| m.net_balance > Decimal::ZERO)
        .map(|m| (m.user_id, m.net_balance))
        .collect();
    let mut debtors: Vec<(Uuid, Decimal)> = member_balances
        .iter()
        .filter(|m| m.net_balance < Decimal::ZERO)
        .map(|m| (m.user_id, -m.net_balance))
        .collect();

    creditors.sort_by(|a, b| b.1.cmp(&a.1));
    debtors.sort_by(|a, b| b.1.cmp(&a.1));

    let mut transfers = Vec::new();
    let mut i = 0;
    let mut j = 0;
    while i < debtors.len() && j < creditors.len() {
        let (debtor_id, owe) = debtors[i];
        let (creditor_id, owed) = creditors[j];
        let pay = owe.min(owed).round_dp(2);
        if pay > Decimal::ZERO {
            transfers.push(SimplifiedTransfer {
                from_user_id: debtor_id,
                to_user_id: creditor_id,
                amount: pay,
            });
        }
        debtors[i].1 -= pay;
        creditors[j].1 -= pay;
        if debtors[i].1 <= dec!(0.00) {
            i += 1;
        }
        if creditors[j].1 <= dec!(0.00) {
            j += 1;
        }
    }

    SquadBalanceReport {
        member_balances,
        simplified_transfers: transfers,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn budget_rule_must_sum_to_100() {
        let valid = vec![
            BudgetAllocation { bucket: "Needs".into(), percentage: dec!(50) },
            BudgetAllocation { bucket: "Wants".into(), percentage: dec!(30) },
            BudgetAllocation { bucket: "Savings".into(), percentage: dec!(20) },
        ];
        assert!(validate_allocations(&valid).is_ok());

        let invalid = vec![
            BudgetAllocation { bucket: "Needs".into(), percentage: dec!(50) },
            BudgetAllocation { bucket: "Wants".into(), percentage: dec!(30) },
        ];
        assert!(validate_allocations(&invalid).is_err());
    }

    #[test]
    fn equal_split_handles_remainder_paise_cleanly() {
        let u1 = Uuid::new_v4();
        let u2 = Uuid::new_v4();
        let u3 = Uuid::new_v4();
        let splits = compute_equal_splits(dec!(100.00), &[u1, u2, u3]).unwrap();
        let sum: Decimal = splits.iter().map(|(_, s)| *s).sum();
        assert_eq!(sum, dec!(100.00));
        assert_eq!(splits[0].1, dec!(33.34));
        assert_eq!(splits[1].1, dec!(33.33));
        assert_eq!(splits[2].1, dec!(33.33));
    }

    #[test]
    fn squad_balances_and_settlements_cancel_out() {
        let a = Uuid::new_v4();
        let b = Uuid::new_v4();
        let c = Uuid::new_v4();
        let d = Uuid::new_v4();

        // A pays 1200 dinner for 4 -> each owes 300; A is owed +900
        let exp = ExpenseBalanceInput {
            paid_by_user_id: a,
            total_amount: dec!(1200.00),
            splits: vec![
                (a, dec!(300.00)),
                (b, dec!(300.00)),
                (c, dec!(300.00)),
                (d, dec!(300.00)),
            ],
        };
        // B pays partial settlement of 150 to A
        let stl = SettlementBalanceInput {
            from_user_id: b,
            to_user_id: a,
            amount: dec!(150.00),
        };

        let report = compute_squad_balances(&[a, b, c, d], &[exp], &[stl]);
        let b_bal = report.member_balances.iter().find(|m| m.user_id == b).unwrap();
        let a_bal = report.member_balances.iter().find(|m| m.user_id == a).unwrap();
        assert_eq!(b_bal.net_balance, dec!(-150.00));
        assert_eq!(a_bal.net_balance, dec!(750.00));
        assert_eq!(report.simplified_transfers.len(), 3);
    }
}
