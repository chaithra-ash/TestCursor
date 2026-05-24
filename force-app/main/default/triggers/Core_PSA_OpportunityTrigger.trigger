/**
 * @description Creates Client Manager Resource Requests for new Service Opportunities.
 */
trigger Core_PSA_OpportunityTrigger on Opportunity (after insert) {
    Core_PSA_OpportunityTriggerHandler.afterInsert(Trigger.new);
}
