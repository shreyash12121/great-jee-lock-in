export type Exam = 'JEE'|'NEET';
export type Profile = { id:string; display_name:string; exam_type:Exam; email:string; is_admin:boolean };
export type Entry = { id:string; user_id:string; entry_date:string; study_hours:number; physics_questions:number; chemistry_questions:number; maths_questions:number|null; biology_questions:number|null; notes:string|null };
export type Period = 'today'|'week'|'all';
export type Standing = Profile & { study_hours:number; physics:number; chemistry:number; third:number; total:number; score:number; streak:number; has_entry:boolean };
