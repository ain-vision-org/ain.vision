// الجملة اللي بتتقال لكل نتيجة فلوس، منقولة من app/lib/money/money_phrases.dart.
import { t } from '../strings';
import type { MoneySpeech } from './logic';

export function moneyPhrase(sp: MoneySpeech): string {
  switch (sp.kind) {
    case 'count': {
      const total = t('moneyCountTotal', { amount: egyptianNumber(sp.total) });
      return sp.values.length === 0
        ? total
        : t('moneyCountAdded', {
            notes: moneyPhrase({ kind: 'scene', values: sp.values }),
            total,
            next: t('moneyCountClear'),
          });
    }
    case 'countReady':
      return t('moneyCountReady');
    case 'unsureCloser':
      return t(sp.otherBill ? 'moneyUnsureOtherCloser' : 'moneyUnsureCloser');
    case 'unsureTip':
      return t(sp.otherBill ? 'moneyUnsureOtherTip' : 'moneyUnsureTip');
    case 'nothing':
      return t('moneyNothing');
    case 'scene': {
      if (!sp.values.length) return t('moneyNothing');
      if (sp.values.length === 1) return oneBill(sp.values[0]);
      const counts = new Map<number, number>();
      for (const v of sp.values) counts.set(v, (counts.get(v) ?? 0) + 1);
      const groups = [...counts.keys()]
        .sort((a, b) => b - a)
        .map((v) => t('moneyGroup', { bills: billsWord(counts.get(v)!), value: egyptianNumber(v) }));
      const total = sp.values.reduce((a, b) => a + b, 0);
      return t('moneyScene', { bills: groups.reduce((a, b) => and(a, b)), total: egyptianNumber(total) });
    }
  }
}

function and(first: string, second: string) {
  return t('andJoin', { first, second });
}

export function oneBill(value: number): string {
  if (![5, 10, 20, 50, 100, 200].includes(value)) throw new Error(`no phrase for ${value}`);
  return t(`money${value}`);
}

export function billsWord(count: number): string {
  if (count === 1) return t('billOne');
  if (count === 2) return t('billTwo');
  if (count <= 10) return t('billsFew', { count: t(`count${count}`) });
  return t('billsMany', { count: egyptianNumber(count) });
}

/** الرقم بالكلام المصري: «خمسة وتلاتين»، «ألف وميتين». */
export function egyptianNumber(n: number): string {
  if (n < 0 || n >= 1_000_000 || !Number.isInteger(n)) return String(n);
  if (n < 1000) return n === 0 ? t('num0') : below1000(n);
  const thousands = Math.floor(n / 1000);
  const rest = n % 1000;
  let head: string;
  if (thousands === 1) head = t('numThousand');
  else if (thousands === 2) head = t('numTwoThousand');
  else if (thousands <= 10) head = t('numThousandsFew', { count: t(`count${thousands}`) });
  else head = t('numThousandsMany', { count: below1000(thousands) });
  return rest === 0 ? head : and(head, below1000(rest));
}

function below1000(n: number): string {
  const hundreds = Math.floor(n / 100);
  const rest = n % 100;
  if (hundreds === 0) return below100(rest);
  const head = t(`num${hundreds * 100}`);
  return rest === 0 ? head : and(head, below100(rest));
}

function below100(n: number): string {
  if (n < 20 || n % 10 === 0) return t(`num${n}`);
  return and(t(`num${n % 10}`), t(`num${n - (n % 10)}`));
}
