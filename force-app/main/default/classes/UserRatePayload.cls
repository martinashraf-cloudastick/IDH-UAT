/**
 * @description Data Transfer Object (DTO) that carries the calculated commission rates
 *              and growth modifiers for a single user from CommissionRateCalculationBatch
 *              to CommissionAmountUpdateBatch.
 *
 *              Batch 1 (CommissionRateCalculationBatch) populates one instance per user.
 *              Batch 2 (CommissionAmountUpdateBatch) reads the instance and selects
 *              the AM or PM rate per AUTR row based on Account.AccountType__c.
 */
public class UserRatePayload {
    
    // -----------------------------------------------------------------------
    // IDH Users — Per Sub-Company Rates
    // (populated when User.Company__c == 'IDH')
    // -----------------------------------------------------------------------
    
    // Commission rates derived from achievement thresholds
    public Decimal amRateAlBorg       = 0;   public Decimal pmRateAlBorg       = 0;
    public Decimal amRateAlMokhtabar  = 0;   public Decimal pmRateAlMokhtabar  = 0;
    public Decimal amRateBorgscan     = 0;   public Decimal pmRateBorgscan     = 0;
    
    // Growth modifiers (visit-based multipliers, separate for AM/Corporate and PM/WalkIn)
    public Decimal growthAMAlBorg       = 0;   public Decimal growthPMAlBorg       = 0;
    public Decimal growthAMAlMokhtabar  = 0;   public Decimal growthPMAlMokhtabar  = 0;
    public Decimal growthAMBorgscan     = 0;   public Decimal growthPMBorgscan     = 0;
    
    // Achievement and visit achievement rates (for AUTR display fields)
    public Decimal achAlBorg          = 0;   public Decimal visAchAlBorg       = 0;
    public Decimal achAlMokhtabar     = 0;   public Decimal visAchAlMokhtabar  = 0;
    public Decimal achBorgscan        = 0;   public Decimal visAchBorgscan     = 0;

    // Walk-In and Corporate achievement ratios (drive PM/AM rate AND growth lookups, also stamped to AUTR)
    public Decimal achWalkAlBorg      = 0;   public Decimal achCorpAlBorg      = 0;
    public Decimal achWalkAlMokhtabar = 0;   public Decimal achCorpAlMokhtabar = 0;
    public Decimal achWalkBorgscan    = 0;   public Decimal achCorpBorgscan    = 0;

    // Walk-In and Corporate visit achievement ratios (drive PM/AM growth visit qualification, also stamped to AUTR where fields exist)
    public Decimal visAchWalkAlBorg      = 0;   public Decimal visAchCorpAlBorg      = 0;
    public Decimal visAchWalkAlMokhtabar = 0;   public Decimal visAchCorpAlMokhtabar = 0;
    public Decimal visAchWalkBorgscan    = 0;   public Decimal visAchCorpBorgscan    = 0;

    // -----------------------------------------------------------------------
    // Single-Company Users — Overall Rates
    // (populated when User.Company__c != 'IDH')
    // -----------------------------------------------------------------------
    
    public Decimal amRateSingle       = 0;   public Decimal pmRateSingle       = 0;
    public Decimal growthAMSingle     = 0;   public Decimal growthPMSingle     = 0;
    public Decimal achSingle          = 0;   public Decimal visAchSingle       = 0;
    public Decimal achWalkSingle      = 0;   public Decimal achCorpSingle      = 0;
    public Decimal visAchWalkSingle   = 0;   public Decimal visAchCorpSingle   = 0;

    // -----------------------------------------------------------------------
    // Meta
    // -----------------------------------------------------------------------
    
    /** Mirrors User.Company__c — 'IDH', 'Al Borg', 'Al Mokhtabar', or 'Borgscan'. */
    public String company;
}