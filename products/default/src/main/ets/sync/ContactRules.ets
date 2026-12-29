import { CONTACT_FIELDS, contactKeys, contactTitle, isBlank, isSamePerson } from '../model/ContactData';
import { PlanRules } from './Planner';

export function contactRules(mode: string): PlanRules {
  return {
    fields: CONTACT_FIELDS,
    mode: mode,
    keys: contactKeys,
    isSame: isSamePerson,
    isBlank: isBlank,
    title: contactTitle
  };
}
