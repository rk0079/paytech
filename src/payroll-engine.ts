export type SalaryInput = {
  basic: number; da?: number; retainingAllowance?: number; hra?: number;
  specialAllowance?: number; otherAllowances?: number; gross: number;
  unpaidDays?: number; payableDays?: number; isEsiEligible?: boolean;
  isDisabled?: boolean; pfOptIn?: boolean; pfExistingMember?: boolean; esiCoverageContinues?: boolean;
  pfWageCeiling?: number; esiWageCeiling?: number; esiDailyExemption?: number;
};
export type StatutoryConfig = {
  pfEmployeeRate: number; pfEmployerRate: number; pfWageCeiling: number;
  epsRate: number; epsWageCeiling: number; edliRate: number; adminRate: number;
  esiEmployeeRate: number; esiEmployerRate: number; esiWageCeiling: number;
  esiDisabledWageCeiling: number; esiDailyExemption: number;
  gujaratPtThreshold: number; gujaratPtMonthly: number;
};
export const defaultStatutoryConfig: StatutoryConfig = {
  pfEmployeeRate: .12, pfEmployerRate: .12, pfWageCeiling: 25000,
  epsRate: .0833, epsWageCeiling: 15000, edliRate: .005, adminRate: .005,
  esiEmployeeRate: .0075, esiEmployerRate: .0325, esiWageCeiling: 21000,
  esiDisabledWageCeiling: 25000, esiDailyExemption: 176,
  gujaratPtThreshold: 12000, gujaratPtMonthly: 200
};
const n = (v: number | undefined) => Math.max(0, Number(v || 0));
const round = (v: number) => Math.round(v);
export function statutoryWages(i: SalaryInput) {
  // Code on Wages wage definition: included components plus the excess of excluded
  // components over 50% of remuneration. Configure components by legal classification.
  const included = n(i.basic) + n(i.da) + n(i.retainingAllowance);
  const remuneration = n(i.gross);
  const excluded = Math.max(0, remuneration - included);
  return included + Math.max(0, excluded - remuneration * .5);
}
export function calculatePayroll(i: SalaryInput, cfg: StatutoryConfig = defaultStatutoryConfig, state = "GJ") {
  const payableRatio = i.payableDays == null || i.payableDays <= 0 ? 1 : Math.max(0, Math.min(1, i.payableDays / (i.payableDays + n(i.unpaidDays))));
  const grossPay = round(n(i.gross) * payableRatio);
  const wages = round(statutoryWages({ ...i, gross: grossPay }));
  const pfBase = Math.min(wages, n(i.pfWageCeiling ?? cfg.pfWageCeiling));
  const pfEligible = i.pfExistingMember !== false || i.pfOptIn === true;
  const employeePf = pfEligible ? round(pfBase * cfg.pfEmployeeRate) : 0;
  const employerPf = pfEligible ? round(pfBase * cfg.pfEmployerRate) : 0;
  const epsBase = Math.min(pfBase, cfg.epsWageCeiling);
  const eps = pfEligible ? round(epsBase * cfg.epsRate) : 0;
  const epfEmployerShare = Math.max(0, employerPf - eps);
  const esiCeiling = i.isDisabled ? cfg.esiDisabledWageCeiling : cfg.esiWageCeiling;
  const esiEligible = i.esiCoverageContinues === true || (i.isEsiEligible !== false && grossPay <= n(i.esiWageCeiling ?? esiCeiling));
  const esiDailyAverage = grossPay / Math.max(1, n(i.payableDays) || 30);
  const esiEmployee = esiEligible && esiDailyAverage > cfg.esiDailyExemption ? Math.ceil(grossPay * cfg.esiEmployeeRate) : 0;
  const esiEmployer = esiEligible ? Math.ceil(grossPay * cfg.esiEmployerRate) : 0;
  const professionalTax = state === "GJ" && grossPay > cfg.gujaratPtThreshold ? cfg.gujaratPtMonthly : 0;
  const totalDeductions = employeePf + esiEmployee + professionalTax;
  return {
    grossPay, statutoryWages: wages, pf: { employee: employeePf, employer: employerPf, eps, epfEmployerShare },
    esi: { employee: esiEmployee, employer: esiEmployer, eligible: esiEligible },
    professionalTax, totalDeductions, netPay: Math.max(0, grossPay - totalDeductions),
    employerCost: grossPay + employerPf + esiEmployer,
    warnings: [
      !i.pfExistingMember && !i.pfOptIn ? "PF membership needs HR verification; existing EPF members generally continue membership after crossing the wage ceiling." : "",
      i.isEsiEligible === false ? "ESI eligibility was manually disabled; retain supporting evidence." : "",
      "Minimum wage, overtime, bonus, gratuity, leave encashment and state-specific deductions are not inferred by this calculator. Apply the effective-dated rule set for the establishment."
    ].filter(Boolean)
  };
}