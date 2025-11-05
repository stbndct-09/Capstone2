// Email Reminder System for Appointments and Consultations
// This file provides email reminder functionality for the admin system

class EmailReminderSystem {
  constructor() {
    this.reminderQueue = [];
    this.isRunning = false;
    this.checkInterval = 60000; // Check every minute
    this.reminderTime = 24 * 60 * 60 * 1000; // 24 hours in milliseconds
  }

  // Initialize the email reminder system
  init() {
    console.log('🔔 Email Reminder System initialized');
    this.startReminderChecker();
  }

  // Start checking for upcoming appointments/consultations
  startReminderChecker() {
    if (this.isRunning) return;
    
    this.isRunning = true;
    setInterval(() => {
      this.checkForUpcomingReminders();
    }, this.checkInterval);
    
    console.log('📧 Email reminder checker started');
  }

  // Check for appointments/consultations that need reminders
  async checkForUpcomingReminders() {
    try {
      const now = new Date();
      const tomorrow = new Date(now.getTime() + this.reminderTime);
      
      // Check appointments
      await this.checkAppointmentReminders(tomorrow);
      
      // Check consultations
      await this.checkConsultationReminders(tomorrow);
      
    } catch (error) {
      console.error('Error checking reminders:', error);
    }
  }

  // Check appointment reminders
  async checkAppointmentReminders(targetDate) {
    try {
      // This would integrate with your existing appointment system
      // For now, we'll create a mock implementation
      const appointments = await this.getAppointmentsForDate(targetDate);
      
      appointments.forEach(appointment => {
        if (!appointment.reminderSent) {
          this.sendAppointmentReminder(appointment);
        }
      });
      
    } catch (error) {
      console.error('Error checking appointment reminders:', error);
    }
  }

  // Check consultation reminders
  async checkConsultationReminders(targetDate) {
    try {
      const consultations = await this.getConsultationsForDate(targetDate);
      
      consultations.forEach(consultation => {
        if (!consultation.reminderSent) {
          this.sendConsultationReminder(consultation);
        }
      });
      
    } catch (error) {
      console.error('Error checking consultation reminders:', error);
    }
  }

  // Send appointment reminder email
  async sendAppointmentReminder(appointment) {
    try {
      const emailData = {
        to: appointment.customerEmail || appointment.email,
        subject: `Reminder: Your appointment is tomorrow at ${appointment.time}`,
        html: this.generateAppointmentEmailHTML(appointment),
        text: this.generateAppointmentEmailText(appointment)
      };

      await this.sendEmail(emailData);
      
      // Mark reminder as sent
      await this.markReminderSent('appointment', appointment.id);
      
      console.log(`📧 Appointment reminder sent to ${appointment.customerName}`);
      
    } catch (error) {
      console.error('Error sending appointment reminder:', error);
    }
  }

  // Send consultation reminder email
  async sendConsultationReminder(consultation) {
    try {
      const emailData = {
        to: consultation.customerEmail || consultation.email,
        subject: `Reminder: Your consultation is tomorrow at ${consultation.time}`,
        html: this.generateConsultationEmailHTML(consultation),
        text: this.generateConsultationEmailText(consultation)
      };

      await this.sendEmail(emailData);
      
      // Mark reminder as sent
      await this.markReminderSent('consultation', consultation.id);
      
      console.log(`📧 Consultation reminder sent to ${consultation.customerName}`);
      
    } catch (error) {
      console.error('Error sending consultation reminder:', error);
    }
  }

  // Generate appointment email HTML
  generateAppointmentEmailHTML(appointment) {
    return `
      <!DOCTYPE html>
      <html>
      <head>
        <style>
          body { font-family: Arial, sans-serif; line-height: 1.6; color: #333; }
          .container { max-width: 600px; margin: 0 auto; padding: 20px; }
          .header { background: #e295b7; color: white; padding: 20px; text-align: center; }
          .content { padding: 20px; background: #f9f9f9; }
          .appointment-details { background: white; padding: 15px; border-radius: 8px; margin: 15px 0; }
          .footer { text-align: center; padding: 20px; color: #666; font-size: 12px; }
        </style>
      </head>
      <body>
        <div class="container">
          <div class="header">
            <h1>📅 Appointment Reminder</h1>
          </div>
          <div class="content">
            <h2>Hello ${appointment.customerName}!</h2>
            <p>This is a friendly reminder that you have an appointment scheduled for tomorrow.</p>
            
            <div class="appointment-details">
              <h3>Appointment Details:</h3>
              <p><strong>Date:</strong> ${appointment.date}</p>
              <p><strong>Time:</strong> ${appointment.time}</p>
              <p><strong>Service:</strong> ${appointment.service}</p>
              <p><strong>Duration:</strong> ${appointment.duration} minutes</p>
              ${appointment.notes ? `<p><strong>Notes:</strong> ${appointment.notes}</p>` : ''}
            </div>
            
            <p>Please arrive 10 minutes early for your appointment.</p>
            <p>If you need to reschedule or cancel, please contact us as soon as possible.</p>
          </div>
          <div class="footer">
            <p>Thank you for choosing our services!</p>
            <p>Bvella Skin Care</p>
          </div>
        </div>
      </body>
      </html>
    `;
  }

  // Generate consultation email HTML
  generateConsultationEmailHTML(consultation) {
    const meetLink = consultation.googleMeetLink || 'https://meet.google.com/wwe-gcjd-cqw';
    
    return `
      <!DOCTYPE html>
      <html>
      <head>
        <style>
          body { font-family: Arial, sans-serif; line-height: 1.6; color: #333; }
          .container { max-width: 600px; margin: 0 auto; padding: 20px; }
          .header { background: #e295b7; color: white; padding: 20px; text-align: center; }
          .content { padding: 20px; background: #f9f9f9; }
          .consultation-details { background: white; padding: 15px; border-radius: 8px; margin: 15px 0; }
          .meet-link { background: #4285f4; color: white; padding: 10px; border-radius: 5px; text-align: center; margin: 15px 0; }
          .footer { text-align: center; padding: 20px; color: #666; font-size: 12px; }
        </style>
      </head>
      <body>
        <div class="container">
          <div class="header">
            <h1>💬 Consultation Reminder</h1>
          </div>
          <div class="content">
            <h2>Hello ${consultation.customerName}!</h2>
            <p>This is a friendly reminder that you have a consultation scheduled for tomorrow.</p>
            
            <div class="consultation-details">
              <h3>Consultation Details:</h3>
              <p><strong>Date:</strong> ${consultation.date}</p>
              <p><strong>Time:</strong> ${consultation.time}</p>
              <p><strong>Type:</strong> ${consultation.consultationType}</p>
              <p><strong>Duration:</strong> ${consultation.duration} minutes</p>
              ${consultation.notes ? `<p><strong>Notes:</strong> ${consultation.notes}</p>` : ''}
            </div>
            
            ${consultation.consultationType === 'virtual' ? `
              <div class="meet-link">
                <h3>🔗 Join Google Meet</h3>
                <p>Click the link below to join your consultation:</p>
                <a href="${meetLink}" style="color: white; text-decoration: none; font-weight: bold;">Join Meeting</a>
              </div>
            ` : ''}
            
            <p>Please be ready 5 minutes before your scheduled time.</p>
            <p>If you need to reschedule or cancel, please contact us as soon as possible.</p>
          </div>
          <div class="footer">
            <p>Thank you for choosing our services!</p>
            <p>Bvella Skin Care</p>
          </div>
        </div>
      </body>
      </html>
    `;
  }

  // Generate plain text versions
  generateAppointmentEmailText(appointment) {
    return `
      Appointment Reminder
      
      Hello ${appointment.customerName}!
      
      This is a friendly reminder that you have an appointment scheduled for tomorrow.
      
      Appointment Details:
      - Date: ${appointment.date}
      - Time: ${appointment.time}
      - Service: ${appointment.service}
      - Duration: ${appointment.duration} minutes
      ${appointment.notes ? `- Notes: ${appointment.notes}` : ''}
      
      Please arrive 10 minutes early for your appointment.
      If you need to reschedule or cancel, please contact us as soon as possible.
      
      Thank you for choosing our services!
      Bvella Skin Care
    `;
  }

  generateConsultationEmailText(consultation) {
    const meetLink = consultation.googleMeetLink || 'https://meet.google.com/wwe-gcjd-cqw';
    
    return `
      Consultation Reminder
      
      Hello ${consultation.customerName}!
      
      This is a friendly reminder that you have a consultation scheduled for tomorrow.
      
      Consultation Details:
      - Date: ${consultation.date}
      - Time: ${consultation.time}
      - Type: ${consultation.consultationType}
      - Duration: ${consultation.duration} minutes
      ${consultation.notes ? `- Notes: ${consultation.notes}` : ''}
      
      ${consultation.consultationType === 'virtual' ? `
      Join Google Meet: ${meetLink}
      ` : ''}
      
      Please be ready 5 minutes before your scheduled time.
      If you need to reschedule or cancel, please contact us as soon as possible.
      
      Thank you for choosing our services!
      Bvella Skin Care
    `;
  }

  // Mock email sending function
  // In a real implementation, this would integrate with an email service like SendGrid, Mailgun, etc.
  async sendEmail(emailData) {
    console.log('📧 Sending email:', {
      to: emailData.to,
      subject: emailData.subject,
      hasHTML: !!emailData.html,
      hasText: !!emailData.text
    });
    
    // Simulate email sending delay
    await new Promise(resolve => setTimeout(resolve, 1000));
    
    // In a real implementation, you would use an email service API here
    // Example with SendGrid:
    /*
    const sgMail = require('@sendgrid/mail');
    sgMail.setApiKey(process.env.SENDGRID_API_KEY);
    
    await sgMail.send({
      to: emailData.to,
      from: 'noreply@bvellaskin.com',
      subject: emailData.subject,
      text: emailData.text,
      html: emailData.html
    });
    */
    
    return { success: true, messageId: 'mock-message-id' };
  }

  // Mock functions for getting data
  async getAppointmentsForDate(date) {
    // This would integrate with your existing appointment system
    // For now, return mock data
    return [];
  }

  async getConsultationsForDate(date) {
    // This would integrate with your existing consultation system
    // For now, return mock data
    return [];
  }

  async markReminderSent(type, id) {
    // This would update the database to mark the reminder as sent
    console.log(`✅ Marked ${type} reminder as sent for ID: ${id}`);
  }
}

// Initialize the email reminder system when the script loads
const emailReminderSystem = new EmailReminderSystem();

// Export for use in other files
if (typeof module !== 'undefined' && module.exports) {
  module.exports = EmailReminderSystem;
} else {
  window.EmailReminderSystem = EmailReminderSystem;
  window.emailReminderSystem = emailReminderSystem;
}

// Auto-initialize if running in browser
if (typeof window !== 'undefined') {
  document.addEventListener('DOMContentLoaded', () => {
    emailReminderSystem.init();
  });
}
