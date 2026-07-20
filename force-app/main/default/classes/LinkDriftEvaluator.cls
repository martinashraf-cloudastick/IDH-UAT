/**
 * @description Determines, per role, whether an Opportunity's linkage code no longer matches the
 * External_Id__c of the account it is currently linked to. Mirrors the key construction in
 * OpportunityAccountLinkBatch so detection and linking stay in lockstep. Company uses a prefix
 * check (customer code + type suffix) so we never reconstruct branch detail — enough to detect a
 * changed customer code without ever over-flagging a still-valid link.
 */
public without sharing class LinkDriftEvaluator {

    private static final String DR_TYPE = '_Dr Lead';
    private static final String BRANCH_TYPE = '_Branch';

    // Mirrors OpportunityAccountLinkBatch.SUFFIX_MAP
    private static final Map<String, String> SUFFIX_MAP = new Map<String, String>{
        'Corporate'   => '_Corporate Lead',
        'Hospitals'   => '_Hospital lead',
        'Clinics'     => '_Clinic Lead',
        'Lab'         => '_Lab Lead',
        'Partnership' => '_Partner Lead',
        'Walk-In'     => '_Walk-In'
    };

    // A lookup is set but its code was CLEARED => the link is stale and must be dropped (blank-code drift).
    public static Boolean isDoctorDrifted(Opportunity opp) {
        if (opp.Doctor__c == null) return false;
        if (String.isBlank(opp.doctorId__c)) return true;
        return opp.Doctor__r == null || opp.Doctor__r.External_Id__c != (opp.doctorId__c + DR_TYPE);
    }

    public static Boolean isBranchDrifted(Opportunity opp) {
        if (opp.Branch__c == null) return false;
        if (String.isBlank(opp.branchId__c)) return true;
        return opp.Branch__r == null || opp.Branch__r.External_Id__c != (opp.branchId__c + BRANCH_TYPE);
    }

    /**
     * Company drift. The company External_Id__c is `customerId + suffix + '_' + branch detail`,
     * EXCEPT for Lab (`customerId + suffix`, no branch detail) — see OpportunityAccountLinkBatch.
     * So company is stale if: the customer code was cleared; OR (non-Lab only) the BRANCH drifted
     * (the company key embeds branch detail); OR the customer code/type prefix no longer matches.
     * The prefix + branch-drift pair catches every visit-restamp case without reconstructing the
     * full key. (Residual gap: a branch account's Region/Area/Sub_Company edited in place without a
     * branchId change is not detected — that is master-data maintenance, not a visit restamp.)
     */
    public static Boolean isCompanyDrifted(Opportunity opp) {
        if (opp.Company__c == null) return false;
        if (String.isBlank(opp.customerId__c)) return true;     // code cleared
        Boolean isLab = (opp.Customer_Account_Type__c == 'Lab');
        if (!isLab && isBranchDrifted(opp)) return true;        // non-Lab company key embeds branch detail
        if (opp.Company__r == null || opp.Company__r.External_Id__c == null) return true;
        String suffix = SUFFIX_MAP.containsKey(opp.Customer_Account_Type__c)
            ? SUFFIX_MAP.get(opp.Customer_Account_Type__c) : '';
        return !opp.Company__r.External_Id__c.startsWith(opp.customerId__c + suffix);
    }
}