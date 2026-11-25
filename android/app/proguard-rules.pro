# Google Mobile Ads brings Room/WorkManager transitively. Room 2.x creates
# WorkDatabase_Impl reflectively, so R8 must preserve its no-arg constructor.
-keep class androidx.work.impl.WorkDatabase { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
