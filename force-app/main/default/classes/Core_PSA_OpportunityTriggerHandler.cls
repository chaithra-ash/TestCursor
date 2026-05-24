/**
 * @description Handler for Core_PSA_OpportunityTrigger; delegates to service classes.
 */
public with sharing class Core_PSA_OpportunityTriggerHandler {

    /**
     * @description Processes after-insert Opportunity events.
     * @param newList Newly inserted Opportunities.
     */
    public static void afterInsert(List<Opportunity> newList) {
        Core_PSA_ResourceRequest_Service.createClientManagerRequests(newList);
    }
}
