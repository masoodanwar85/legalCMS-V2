component {

    /**
     * Configure the ColdBox Scheduler
     */
    function configure() {
        /**
         * --------------------------------------------------------------------------
         * Configuration Methods
         * --------------------------------------------------------------------------
         * From here you can set global configurations for the scheduler
         * - setTimezone( ) : change the timezone for ALL tasks
         * - setExecutor( executorObject ) : change the executor if needed
         */



        /**
         * --------------------------------------------------------------------------
         * Register Scheduled Tasks
         * --------------------------------------------------------------------------
         * You register tasks with the task() method and get back a ColdBoxScheduledTask object
         * that you can use to register your tasks configurations.
         */

        // Firm exports are kept for a day; this deletes the files after.
        task( "purge-firm-exports" )
            .call( () => getInstance( "FirmExportService@core" ).purgeExpired() )
            .everyHour();

        // Hourly so each firm's morning comes round in its own time zone, and
        // a failed send is tried again within the hour. Sends each reminder
        // once however often it runs.
        task( "reminder-emails" )
            .call( () => getInstance( "ReminderEmailService@core" ).run( now() ) )
            .everyHour();
    }

    /**
     * Called before the scheduler is going to be shutdown
     */
    function onShutdown() {
    }

    /**
     * Called after the scheduler has registered all schedules
     */
    function onStartup() {
    }

    /**
     * Called whenever ANY task fails
     *
     * @task      The task that got executed
     * @exception The ColdFusion exception object
     */
    function onAnyTaskError(required task, required exception) {
    }

    /**
     * Called whenever ANY task succeeds
     *
     * @task   The task that got executed
     * @result The result (if any) that the task produced
     */
    function onAnyTaskSuccess(required task, result) {
    }

    /**
     * Called before ANY task runs
     *
     * @task The task about to be executed
     */
    function beforeAnyTask(required task) {
    }

    /**
     * Called after ANY task runs
     *
     * @task   The task that got executed
     * @result The result (if any) that the task produced
     */
    function afterAnyTask(required task, result) {
    }

}
