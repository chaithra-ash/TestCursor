/**
 * @description Creates Client Manager Resource Requests for new Service Opportunities.
 */
public with sharing class Core_PSA_ResourceRequest_Service {

    private static final String CLIENT_MANAGER_ROLE = 'Client Manager';
    private static final String STATUS_READY_TO_STAFF = 'Ready to Staff';
    private static final Decimal REQUESTED_HOURS = 60;
    private static final String PROJECT_DATE_ERROR =
        'Project Start Date and Project End Date are required and End Date must be ' +
        'on or after Start Date to create the Client Manager Resource Request.';

    /**
     * @description Entry point from Opportunity after-insert handler.
     * @param newOpps Newly inserted Opportunities.
     */
    public static void createClientManagerRequests(List<Opportunity> newOpps) {
        List<Opportunity> serviceOpps = filterServiceOpportunities(newOpps);
        if (serviceOpps.isEmpty()) {
            return;
        }

        List<Opportunity> validOpps = validateProjectDates(serviceOpps);
        if (validOpps.isEmpty()) {
            return;
        }

        Set<Id> oppIds = new Map<Id, Opportunity>(validOpps).keySet();
        Set<Id> oppsWithExistingRr = getOppsWithExistingClientManagerRr(oppIds);
        List<pse__Resource_Request__c> requests = buildResourceRequests(validOpps, oppsWithExistingRr);

        if (!requests.isEmpty()) {
            insertResourceRequests(requests, new Map<Id, Opportunity>(validOpps));
        }
    }

    /**
     * @description Returns Opportunities flagged as Service Opportunities.
     */
    private static List<Opportunity> filterServiceOpportunities(List<Opportunity> opps) {
        List<Opportunity> serviceOpps = new List<Opportunity>();
        for (Opportunity opp : opps) {
            if (opp.pse__Is_Services_Opportunity__c == true) {
                serviceOpps.add(opp);
            }
        }
        return serviceOpps;
    }

    /**
     * @description Validates project dates; adds errors on invalid Opportunities.
     */
    private static List<Opportunity> validateProjectDates(List<Opportunity> opps) {
        List<Opportunity> validOpps = new List<Opportunity>();
        for (Opportunity opp : opps) {
            if (isProjectDateValid(opp)) {
                validOpps.add(opp);
            } else {
                opp.addError(PROJECT_DATE_ERROR);
            }
        }
        return validOpps;
    }

    private static Boolean isProjectDateValid(Opportunity opp) {
        if (opp.Project_Start_Date__c == null || opp.Project_End_Date__c == null) {
            return false;
        }
        return opp.Project_End_Date__c >= opp.Project_Start_Date__c;
    }

    /**
     * @description Returns Opportunity Ids that already have a Client Manager RR.
     */
    private static Set<Id> getOppsWithExistingClientManagerRr(Set<Id> oppIds) {
        Set<Id> oppsWithRr = new Set<Id>();
        for (pse__Resource_Request__c rr : [
            SELECT pse__Opportunity__c
            FROM pse__Resource_Request__c
            WHERE pse__Opportunity__c IN :oppIds
              AND pse__Resource_Role__c = :CLIENT_MANAGER_ROLE
        ]) {
            oppsWithRr.add(rr.pse__Opportunity__c);
        }
        return oppsWithRr;
    }

    /**
     * @description Builds Resource Request records for eligible Opportunities.
     */
    private static List<pse__Resource_Request__c> buildResourceRequests(
        List<Opportunity> opps,
        Set<Id> oppsWithExistingRr
    ) {
        List<pse__Resource_Request__c> requests = new List<pse__Resource_Request__c>();
        for (Opportunity opp : opps) {
            if (!oppsWithExistingRr.contains(opp.Id)) {
                requests.add(mapOpportunityToResourceRequest(opp));
            }
        }
        return requests;
    }

    private static pse__Resource_Request__c mapOpportunityToResourceRequest(Opportunity opp) {
        return new pse__Resource_Request__c(
            pse__Opportunity__c = opp.Id,
            pse__Resource_Role__c = CLIENT_MANAGER_ROLE,
            pse__SOW_Hours__c = REQUESTED_HOURS,
            pse__Start_Date__c = opp.Project_Start_Date__c,
            pse__End_Date__c = opp.Project_End_Date__c,
            pse__Status__c = STATUS_READY_TO_STAFF,
            pse__Region__c = opp.pse__Region__c,
            pse__Practice__c = opp.pse__Practice__c,
            pse__Group__c = opp.pse__Group__c
        );
    }

    /**
     * @description Inserts Resource Requests with DML exception handling.
     */
    private static void insertResourceRequests(
        List<pse__Resource_Request__c> requests,
        Map<Id, Opportunity> oppById
    ) {
        try {
            insert requests;
        } catch (DmlException ex) {
            handleDmlException(ex, requests, oppById);
        }
    }

    private static void handleDmlException(
        DmlException ex,
        List<pse__Resource_Request__c> requests,
        Map<Id, Opportunity> oppById
    ) {
        for (Integer i = 0; i < ex.getNumDml(); i++) {
            Integer rowIndex = ex.getDmlIndex(i);
            Id oppId = requests[rowIndex].pse__Opportunity__c;
            if (oppById.containsKey(oppId)) {
                oppById.get(oppId).addError(ex.getDmlMessage(i));
            }
        }
    }
}
